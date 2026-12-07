/**
 * @Author csx
 * @DateTime 2026/12/04
 * @TODO SecurePage ef_secure 国密安全通信演示:
 *  ①SM2握手 ②SM4加密请求+HMAC-SM3签名 ③攻击演示(篡改/重放/会话过期) ④国密HTTPS(TLCP)
 *  需要先启动服务端 tools/ef-secure-java(端口18093),手机/平板与电脑在同一局域网
 */
import { rcp } from '@kit.RemoteCommunicationKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { EfRcp, EfRcpClientApi } from '@yunkss/ef_rcp';
import { EfSecure, EfSecureInterceptor, EfTlcp, efSecureConfig, SecureConst } from '@yunkss/ef_secure';
import { AppConfig } from '../common/AppConfig';

/**
 * 接口统一返回格式
 */
interface ApiResult {
  code?: number;
  msg?: string;
  data?: Object;
}

/**
 * 报文框参数(@Builder用对象传参,内容变化时才会刷新)
 */
interface BoxParam {
  title: string;
  content: string;
  color: string;
}

/**
 * 演示用"中间人":排在EfSecure拦截器后面,看到的就是实际发到网络上的报文。
 * 用来抓包(重放攻击要用)和篡改报文。正式项目不需要它。
 */
class ManInTheMiddle implements rcp.Interceptor {
  /**
   * 下一次请求是否篡改请求体
   */
  tamper: boolean = false;
  /**
   * 抓到的最后一个加密请求
   */
  lastUrl: string = '';
  lastMethod: string = '';
  lastHeaders: rcp.RequestHeaders = {};
  lastBody: string = '';

  async intercept(context: rcp.RequestContext, next: rcp.RequestHandler): Promise<rcp.Response> {
    const request = context.request;
    if (request.headers && request.headers[SecureConst.H_SIGN]) {
      const body = typeof request.content === 'string' ? request.content as string : '';
      //1.篡改:把密文改掉一个字符(被篡改的请求不作为重放素材,它本身就会被服务端拒绝)
      if (this.tamper && body.length > 10) {
        this.tamper = false;
        const ch = body.charAt(10) === 'A' ? 'B' : 'A';
        request.content = body.substring(0, 10) + ch + body.substring(11);
        return next.handle(context);
      }
      //2.抓包:记下完整的加密报文,用于重放演示
      this.lastUrl = request.url.href;
      this.lastMethod = request.method;
      this.lastHeaders = {};
      Object.entries(request.headers).forEach((row) => {
        this.lastHeaders[row[0]] = row[1];
      });
      this.lastBody = body;
    }
    return next.handle(context);
  }
}

@Component
export struct SecurePage {
  @Consume('NavPathStack') pageStack: NavPathStack;
  //服务端地址(电脑的局域网IP + ef-secure-java端口)
  @State serverUrl: string = AppConfig.SECURE_URL;
  @State tip: string = '先启动 tools/ef-secure-java,再点下面的按钮';
  //①握手
  @State hsKey: string = '';
  @State hsSessionId: string = '';
  @State hsCount: number = 0;
  @State countdown: string = '--';
  //②加密请求
  @State plainInput: string = '{"name":"张三","phone":"13800138000","amount":"8888.00"}';
  @State reqCipher: string = '';
  @State respCipher: string = '';
  @State respPlain: string = '';
  //③攻击演示
  @State attackLogs: string[] = [];
  //④TLCP
  @State tlcpHost: string = AppConfig.TLCP_HOST;
  @State tlcpMutual: boolean = true;
  @State tlcpResult: string = '';
  private secure?: EfSecureInterceptor;
  private api?: EfRcpClientApi;
  private mitm: ManInTheMiddle = new ManInTheMiddle();
  private timer: number = -1;

  aboutToAppear(): void {
    //会话有效期倒计时
    this.timer = setInterval(() => {
      if (!this.secure || !this.secure.info().sessionId) {
        this.countdown = '--';
        return;
      }
      const left = Math.max(0, Math.floor((this.secure.info().expireAt - Date.now()) / 1000));
      this.countdown = `${Math.floor(left / 60)}分${left % 60}秒`;
    }, 1000);
  }

  aboutToDisappear(): void {
    clearInterval(this.timer);
  }

  /**
   * 创建加密通道:和README里EntryAbility的写法一样,只是多了演示用的onTrace和中间人
   */
  private async connect(): Promise<boolean> {
    if (this.api) {
      return true;
    }
    //1.获取服务端SM2公钥。演示接口,正式项目请把公钥直接写在代码里: serverPubKey: '04xxxx...'
    const plainApi = new EfRcpClientApi(EfRcp.newInstance().setBaseURL(this.serverUrl).create());
    const pk = await plainApi.get<ApiResult>({ url: '/public/demo/pubKey', loading: false });
    if (pk.error || !pk.data?.data) {
      this.tip = `连不上服务端 ${this.serverUrl}:${pk.error?.message ?? '无公钥'}。请确认已启动 tools/ef-secure-java,且地址是电脑的局域网IP`;
      return false;
    }
    //2.创建加密拦截器,只有serverPubKey必填
    this.secure = EfSecure.interceptor({
      serverPubKey: pk.data.data as string,
      excludes: ['/public/'],
      //调试回调:默认不设置,这里用来把每一步显示到页面上
      onTrace: (trace: efSecureConfig.secureTrace) => this.onTrace(trace)
    });
    //3.加到rcp实例上,之后的请求自动加解密(mitm只是演示攻击用,正式项目不要加)
    this.api = new EfRcpClientApi(EfRcp.newInstance()
      .setBaseURL(this.serverUrl)
      .addCustomInterceptors([this.secure, this.mitm])
      .create());
    return true;
  }

  /**
   * 修改服务端地址后重新创建
   */
  private resetClient(): void {
    this.api = undefined;
    this.secure = undefined;
    this.hsKey = '';
    this.hsSessionId = '';
    this.hsCount = 0;
  }

  /**
   * 拦截器每一步的回调
   */
  private onTrace(trace: efSecureConfig.secureTrace): void {
    const f = trace.fields;
    if (trace.stage === 'handshake') {
      this.hsKey = f['key'] ?? '';
      this.hsSessionId = f['sessionId'] ?? '';
      this.hsCount = this.secure ? this.secure.info().handshakeCount : 0;
      this.log(`🤝 ${trace.title}:sessionId=${f['sessionId']},有效期${f['expiresIn']}秒`);
    } else if (trace.stage === 'request') {
      this.reqCipher = `${f['method']} ${trace.url}\n` +
        `X-Ef-Session: ${f['sessionId']}\nX-Ef-Timestamp: ${f['timestamp']}\nX-Ef-Nonce: ${f['nonce']}\n` +
        `X-Ef-Sign: ${f['sign']}\n\n${f['body']}`;
    } else if (trace.stage === 'response') {
      this.respCipher = `HTTP ${f['status']}\nX-Ef-Timestamp: ${f['timestamp']}\nX-Ef-Nonce: ${f['nonce']}\n` +
        `X-Ef-Sign: ${f['sign']}\n\n${f['body']}`;
      this.respPlain = f['plain'] ?? '';
    } else if (trace.stage === 'reject') {
      this.log(`⛔ 服务端拒绝 HTTP ${f['status']} ${f['error']}:${f['msg']}`);
    } else if (trace.stage === 'retry') {
      this.log(`🔄 服务端返回 HTTP ${f['status']} ${f['error']}:${f['msg']},自动重新握手并重试`);
    }
  }

  private log(text: string): void {
    this.attackLogs.push(text);
  }

  /**
   * ①握手:第一次请求时自动握手,这里先清掉会话再发一个请求来演示
   */
  private async handshake(): Promise<void> {
    if (!await this.connect()) {
      return;
    }
    this.secure?.reset();
    const res = await this.api!.get<ApiResult>({ url: '/api/user/1', loading: false });
    this.tip = res.error ? `握手失败:${res.error.message}` : '握手成功,后续请求都使用这个会话加密';
  }

  /**
   * ②发送加密请求:业务代码和普通请求完全一样
   */
  private async send(): Promise<void> {
    if (!await this.connect()) {
      return;
    }
    let body: Record<string, Object>;
    try {
      body = JSON.parse(this.plainInput) as Record<string, Object>;
    } catch (e) {
      this.tip = '业务明文需要是JSON格式';
      return;
    }
    this.reqCipher = '';
    this.respCipher = '';
    this.respPlain = '';
    const res = await this.api!.post<ApiResult>({ url: '/api/echo', query: body, loading: false });
    this.tip = res.error ? `请求失败:${res.error.message}` : `请求成功,res.data 已经是明文:${JSON.stringify(res.data)}`;
  }

  /**
   * ③-1 篡改报文:中间人把密文改掉一个字符,服务端验签失败拒绝
   */
  private async attackTamper(): Promise<void> {
    if (!await this.connect()) {
      return;
    }
    this.attackLogs = ['【篡改报文】中间人把发出的密文改掉1个字符...'];
    this.mitm.tamper = true;
    const res = await this.api!.post<ApiResult>({ url: '/api/echo', query: JSON.parse(this.plainInput) as Record<string, Object>, loading: false });
    this.log(res.error ? `结果:请求被拒绝,App收到错误(${res.error.code}):${res.error.message}` : '结果:意外成功');
  }

  /**
   * ③-2 重放请求:把抓到的最后一个加密请求原样再发一次,服务端发现nonce已用过拒绝
   */
  private async attackReplay(): Promise<void> {
    if (!this.mitm.lastUrl) {
      this.attackLogs = ['【重放请求】还没有抓到请求,请先点 ②发送加密请求'];
      return;
    }
    this.attackLogs = [`【重放请求】把抓到的报文原样重发:${this.mitm.lastMethod} ${this.mitm.lastUrl}`];
    const session = rcp.createSession();
    try {
      const request = new rcp.Request(this.mitm.lastUrl, this.mitm.lastMethod, this.mitm.lastHeaders,
        this.mitm.lastBody ? this.mitm.lastBody : undefined);
      const response = await session.fetch(request);
      const error = response.headers[SecureConst.H_ERROR] as string;
      if (error) {
        //服务端拒绝时返回明文JSON:{"code":403,"error":"EF_REPLAY","msg":"中文原因"}
        const result = JSON.parse(response.toString() ?? '{}') as ApiResult;
        this.log(`⛔ 服务端拒绝 HTTP ${response.statusCode} ${error}:${result.msg}`);
      } else {
        this.log(`结果:HTTP ${response.statusCode},服务端接受了该报文(它之前没有被服务端处理过)`);
      }
    } catch (e) {
      this.log(`发送失败:${(e as BusinessError).message}`);
    } finally {
      session.close();
    }
  }

  /**
   * ③-3 过期会话:服务端清空会话(模拟服务端重启),App收到会话失效后自动重新握手、重发请求
   */
  private async attackExpire(): Promise<void> {
    if (!await this.connect()) {
      return;
    }
    if (!this.secure?.info().sessionId) {
      this.attackLogs = ['【过期会话】还没有会话,请先点 ①建立安全会话'];
      return;
    }
    this.attackLogs = [`【过期会话】当前会话 ${this.secure.info().sessionId},让服务端清空所有会话...`];
    await this.api!.post<ApiResult>({ url: '/public/demo/expireSessions', loading: false });
    const res = await this.api!.post<ApiResult>({ url: '/api/echo', query: JSON.parse(this.plainInput) as Record<string, Object>, loading: false });
    this.log(res.error ? `结果:失败 ${res.error.message}` : `✅ 结果:业务代码无感知,请求成功,新会话 ${this.secure.info().sessionId}`);
  }

  /**
   * ④国密HTTPS(TLCP):证书放在 resources/rawfile/tlcp/ 下
   */
  private async tlcpRequest(): Promise<void> {
    if (!EfTlcp.isSupported()) {
      this.tlcpResult = '当前系统低于API20(HarmonyOS 6.0),不支持TLCP';
      return;
    }
    //1.证书从rawfile复制到沙箱(TLCP只认沙箱路径)
    const caPath = EfTlcp.prepareCert('tlcp/ca.crt');
    const signCert = EfTlcp.prepareCert('tlcp/client_sign.crt');
    const signKey = EfTlcp.prepareCert('tlcp/client_sign.key');
    const encCert = EfTlcp.prepareCert('tlcp/client_enc.crt');
    const encKey = EfTlcp.prepareCert('tlcp/client_enc.key');
    if (!caPath || !signCert || !signKey || !encCert || !encKey) {
      this.tlcpResult = '未找到TLCP测试证书:请把 ca.crt、client_sign.crt/key、client_enc.crt/key 放到 ' +
        'entry/src/main/resources/rawfile/tlcp/ 后重新打包(服务端部署见 docs/TLCP测试部署方案.md)';
      return;
    }
    //2.发请求,用法和普通请求一样,多了CA和客户端双证书
    const port = this.tlcpMutual ? 24443 : 24444;
    this.tlcpResult = `请求 ${this.tlcpHost}:${port} ...`;
    const res = await EfTlcp.request<Object>({
      url: `${this.tlcpHost}:${port}/hello.json`,
      caPath: caPath,
      clientCert: { certPath: signCert, keyPath: signKey },
      clientEncCert: { certPath: encCert, keyPath: encKey }
    });
    if (res.error) {
      const notDeployed = res.error.code === 2300007 || res.error.code === 2300028;
      this.tlcpResult = (notDeployed ? 'TLCP服务端未部署或连不上。' : '') + `错误码${res.error.code}:${res.error.message}`;
    } else {
      this.tlcpResult = `✅ HTTP ${res.statusCode}(${this.tlcpMutual ? '双向认证' : '单向认证'})\n` +
        `响应:${JSON.stringify(res.data)}\n` +
        '协商套件:系统http接口不返回协商的套件名;TLCP只会协商国密套件(ECC/ECDHE-SM2-SM4-CBC/GCM-SM3)';
    }
  }

  @Builder
  sectionTitle(text: string) {
    Text(text).fontSize(17).fontWeight(FontWeight.Bold).margin({ top: 16, bottom: 8 })
  }

  @Builder
  box(param: BoxParam) {
    Column({ space: 4 }) {
      Text(param.title).fontSize(13).fontWeight(FontWeight.Medium).fontColor(param.color)
      Text(param.content ? param.content : '(等待发送)')
        .fontSize(12)
        .fontColor('#333333')
        .wordBreak(WordBreak.BREAK_ALL)
    }
    .alignItems(HorizontalAlign.Start)
    .padding(10)
    .width('100%')
    .height('100%')
    .borderRadius(8)
    .border({ width: 1, color: param.color })
    .backgroundColor('#FAFAFA')
  }

  build() {
    NavDestination() {
      Scroll() {
        Column() {
          //服务端地址
          Row({ space: 8 }) {
            Text('服务端').fontSize(14)
            TextInput({ text: this.serverUrl })
              .layoutWeight(1)
              .onChange((value: string) => {
                this.serverUrl = value;
                this.resetClient();
              })
          }

          Text(this.tip).fontSize(13).fontColor('#1677FF').margin({ top: 8 }).width('100%')

          //①握手
          this.sectionTitle('① SM2握手:协商会话密钥')
          Button('建立安全会话').id('secureHandshake').onClick(() => this.handshake())
          Column({ space: 4 }) {
            Text(`会话ID:${this.hsSessionId ? this.hsSessionId : '--'}`).fontSize(13)
            Text(`有效期倒计时:${this.countdown}    累计握手:${this.hsCount}次`).fontSize(13)
            Text(`SM2加密后的会话密钥(只有服务端私钥能解开):${this.hsKey ? this.hsKey : '--'}`)
              .fontSize(12)
              .fontColor('#666666')
              .wordBreak(WordBreak.BREAK_ALL)
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
          .margin({ top: 8 })

          //②加密请求
          this.sectionTitle('② 发送加密请求:SM4加密 + 时间戳/nonce/HMAC-SM3签名')
          TextArea({ text: this.plainInput })
            .height(60)
            .onChange((value: string) => {
              this.plainInput = value;
            })
          Button('发送加密请求').id('secureSend').margin({ top: 8 }).onClick(() => this.send())
          GridRow({ columns: { sm: 1, md: 2, lg: 4 }, gutter: 8 }) {
            GridCol() {
              this.box({ title: '1.业务明文', content: this.plainInput, color: '#52C41A' })
            }.height(220)

            GridCol() {
              this.box({ title: '2.实际发出的报文(密文)', content: this.reqCipher, color: '#FA8C16' })
            }.height(220)

            GridCol() {
              this.box({ title: '3.服务端返回(密文)', content: this.respCipher, color: '#FA8C16' })
            }.height(220)

            GridCol() {
              this.box({ title: '4.自动验签解密后的明文', content: this.respPlain, color: '#52C41A' })
            }.height(220)
          }
          .margin({ top: 8 })

          //③攻击演示
          this.sectionTitle('③ 攻击演示')
          Row({ space: 8 }) {
            Button('篡改报文').id('secureTamper').backgroundColor('#FF4D4F').onClick(() => this.attackTamper())
            Button('重放请求').id('secureReplay').backgroundColor('#FF4D4F').onClick(() => this.attackReplay())
            Button('过期会话').id('secureExpire').backgroundColor('#FF4D4F').onClick(() => this.attackExpire())
          }

          Column({ space: 6 }) {
            ForEach(this.attackLogs, (item: string) => {
              Text(item).fontSize(13).width('100%')
            })
          }
          .padding(10)
          .margin({ top: 8 })
          .width('100%')
          .borderRadius(8)
          .backgroundColor('#FFF7F7')

          //④TLCP
          this.sectionTitle('④ 国密HTTPS(TLCP,需要API20+)')
          Row({ space: 8 }) {
            TextInput({ text: this.tlcpHost })
              .layoutWeight(1)
              .onChange((value: string) => {
                this.tlcpHost = value;
              })
            Text(this.tlcpMutual ? '双向认证:24443' : '单向认证:24444').fontSize(13)
            Toggle({ type: ToggleType.Switch, isOn: this.tlcpMutual })
              .onChange((isOn: boolean) => {
                this.tlcpMutual = isOn;
              })
          }

          Button('TLCP请求').id('secureTlcp').margin({ top: 8 }).onClick(() => this.tlcpRequest())
          Text(this.tlcpResult).fontSize(13).margin({ top: 8 }).width('100%').wordBreak(WordBreak.BREAK_ALL)
        }
        .alignItems(HorizontalAlign.Start)
        .padding(16)
        .width('100%')
      }
      .width('100%')
      .height('100%')
    }
    .title('efSecure 国密安全通信')
  }
}
