/**
 * @Author csx
 * @DateTime 2026/12/04 16:00
 * @TODO SocketPage efSocket长连接演示:状态指示、聊天收发、按type分发、实时日志、断线重连、离线队列、二进制
 * 服务端使用 tools/ws-mock/server.mjs(node tools/ws-mock/server.mjs),平板与电脑在同一局域网,地址可在页面上修改
 */
import { EfSocket, EfSocketError, EfSocketMessage, EfSocketState } from '@yunkss/ef_socket';
import { ToastUtil } from '@yunkss/eftool';
import { LengthMetrics } from '@kit.ArkUI';
import { AppConfig } from '../common/AppConfig';

/**
 * 服务端推送的聊天消息 {"type":"chat","text":"..."}
 */
interface ChatMsg {
  type: string;
  text: string;
  from?: string;
}

/**
 * 服务端推送的通知 {"type":"notice","text":"..."}
 */
interface NoticeMsg {
  type: string;
  text: string;
}

/**
 * 发给ws-mock的演示控制指令
 */
interface MockCmd {
  cmd: string;
  ms?: number;
  text?: string;
}

/**
 * 聊天区的一行
 */
class ChatLine {
  id: number = 0;
  mine: boolean = false;
  text: string = '';
  tag: string = '';
}

/**
 * 日志面板的一行
 */
class LogLine {
  id: number = 0;
  time: string = '';
  text: string = '';
  color: string = '#333333';
}

@Component
export struct SocketPage {
  @Consume('NavPathStack') pageStack: NavPathStack;
  //ws-mock的演示路径,可在页面上修改
  @State url: string = `${AppConfig.WS_HOST}/demo`;
  @State state: EfSocketState = 'closed';
  @State retry: number = 0;
  @State queueSize: number = 0;
  @State input: string = '';
  @State chats: ChatLine[] = [];
  @State logs: LogLine[] = [];
  private ws?: EfSocket;
  private seq: number = 0;
  private chatScroller: Scroller = new Scroller();

  aboutToDisappear(): void {
    //离开页面时关闭连接,关闭后不会再自动重连
    this.ws?.close();
  }

  /**
   * 连接:创建EfSocket -> 订阅 -> connect(),页面上的用法就是最简单的接入方式
   */
  private async connect(): Promise<void> {
    //1.创建,同名(demo)再次create会先关闭旧连接,所以改了地址直接重新连接即可
    this.ws = EfSocket.create({
      name: 'demo',
      url: this.url,
      //演示用应用层心跳且间隔短,方便在日志里看到每次心跳;实际项目不传heartbeat,保持默认即可
      heartbeat: { mode: 'app', interval: 5000, timeout: 3000 },
      //演示时把最大重连间隔调小,实际项目保持默认30秒即可
      reconnect: { delay: 1000, maxDelay: 8000 }
    });
    let ws = this.ws;
    //2.连接状态
    ws.onState((state: EfSocketState) => {
      this.state = state;
      this.retry = ws.retryCount();
      this.queueSize = ws.queueSize();
    });
    //3.按type分发:chat进聊天区,notice弹Toast
    ws.on<ChatMsg>('chat', (data: ChatMsg) => {
      this.addChat(false, data.text, '服务端');
    });
    ws.on<NoticeMsg>('notice', (data: NoticeMsg) => {
      ToastUtil.showToast(data.text);
      this.addLog('收到通知:' + data.text, '#1677FF');
    });
    //4.二进制消息
    ws.onBinary((data: ArrayBuffer) => {
      this.addLog(`收到二进制 ${data.byteLength} 字节:${SocketPage.hex(data)}`, '#1677FF');
    });
    //5.错误信息是中文,并说明了怎么处理
    ws.onError((err: EfSocketError) => {
      this.addLog(`错误 ${err.code}:${err.message}`, '#E84026');
    });
    //6.运行日志:心跳收发、第几次重连、等多久、离线补发
    ws.onLog((content: string) => {
      this.addLog(content, '#333333');
      this.queueSize = ws.queueSize();
      //离线队列补发完,把排队中的消息标记为已补发
      if (this.queueSize === 0) {
        this.markFlushed();
      }
    });
    //7.连接,失败也会自动重连,这里只是把首次结果打到日志里
    let res = await ws.connect();
    if (res.error) {
      this.addLog('首次连接失败:' + res.error.message, '#E84026');
    }
  }

  /**
   * 发送聊天消息,断线时会进入离线队列,重连后自动补发
   * @param text 内容
   */
  private async sendChat(text: string): Promise<void> {
    if (!this.ws || text.trim().length === 0) {
      return;
    }
    let msg: ChatMsg = { type: 'chat', text: text };
    let res = await this.ws.send(msg);
    if (res.error) {
      this.addChat(true, text, '发送失败');
      this.addLog(res.error.message, '#E84026');
    } else {
      this.addChat(true, text, res.data === 'queued' ? '离线排队中' : '已发送');
    }
    this.queueSize = this.ws.queueSize();
  }

  /**
   * 给ws-mock发送控制指令
   * @param cmd 指令
   */
  private async sendCmd(cmd: MockCmd): Promise<void> {
    if (!this.ws || !this.ws.isOpen()) {
      ToastUtil.showToast('请先连接');
      return;
    }
    await this.ws.send(cmd);
  }

  /**
   * 演示离线队列:让服务端停止服务6秒,断线期间连发3条消息,重连后按顺序补发
   */
  private async offlineDemo(): Promise<void> {
    if (!this.ws || !this.ws.isOpen()) {
      ToastUtil.showToast('请先连接');
      return;
    }
    this.addLog('让服务端停止服务6秒,断线期间发送3条消息', '#722ED1');
    let pause: MockCmd = { cmd: 'pause', ms: 6000 };
    await this.ws.send(pause);
    //等连接断开
    for (let i = 0; i < 30 && this.ws.isOpen(); i++) {
      await SocketPage.sleep(100);
    }
    for (let i = 1; i <= 3; i++) {
      await this.sendChat(`离线消息${i}`);
    }
  }

  /**
   * 发送16字节二进制,ws-mock会原样回显
   */
  private async sendBinary(): Promise<void> {
    if (!this.ws) {
      return;
    }
    let bytes = new Uint8Array(16);
    for (let i = 0; i < bytes.length; i++) {
      bytes[i] = i * 16 + i;
    }
    let res = await this.ws.send(bytes);
    this.addLog(res.error ? res.error.message : `发送二进制 16 字节(${res.data})`, res.error ? '#E84026' : '#722ED1');
  }

  private addChat(mine: boolean, text: string, tag: string): void {
    let line = new ChatLine();
    line.id = ++this.seq;
    line.mine = mine;
    line.text = text;
    line.tag = tag;
    this.chats.push(line);
    if (this.chats.length > 100) {
      this.chats.shift();
    }
    setTimeout(() => {
      this.chatScroller.scrollEdge(Edge.Bottom);
    }, 50);
  }

  private markFlushed(): void {
    if (!this.chats.some((item: ChatLine) => item.tag === '离线排队中')) {
      return;
    }
    this.chats = this.chats.map((item: ChatLine): ChatLine => {
      if (item.tag !== '离线排队中') {
        return item;
      }
      let line = new ChatLine();
      line.id = item.id;
      line.mine = item.mine;
      line.text = item.text;
      line.tag = '已补发';
      return line;
    });
  }

  private addLog(text: string, color: string): void {
    let line = new LogLine();
    line.id = ++this.seq;
    let d = new Date();
    line.time = `${SocketPage.pad(d.getHours())}:${SocketPage.pad(d.getMinutes())}:${SocketPage.pad(d.getSeconds())}`;
    line.text = text;
    line.color = color;
    //最新的在最上面
    this.logs.unshift(line);
    if (this.logs.length > 200) {
      this.logs.pop();
    }
  }

  private stateText(): string {
    switch (this.state) {
      case 'connecting':
        return '连接中';
      case 'open':
        return '已连接';
      case 'reconnecting':
        return `重连中(第${this.retry}次)`;
      default:
        return '已断开';
    }
  }

  private stateColor(): string {
    switch (this.state) {
      case 'connecting':
        return '#1677FF';
      case 'open':
        return '#52C41A';
      case 'reconnecting':
        return '#FA8C16';
      default:
        return '#999999';
    }
  }

  private static pad(n: number): string {
    return n < 10 ? '0' + n : '' + n;
  }

  private static hex(data: ArrayBuffer): string {
    let arr = new Uint8Array(data);
    let parts: string[] = [];
    for (let i = 0; i < arr.length && i < 16; i++) {
      parts.push((arr[i] < 16 ? '0' : '') + arr[i].toString(16));
    }
    return parts.join(' ');
  }

  private static sleep(ms: number): Promise<void> {
    return new Promise<void>((resolve) => {
      setTimeout(resolve, ms);
    });
  }

  @Builder
  DemoButton(label: string, color: string, action: () => void) {
    Button(label)
      .fontSize(14)
      .height(36)
      .backgroundColor(color)
      .onClick(action)
  }

  build() {
    NavDestination() {
      Row({ space: 12 }) {
        //左侧:状态、操作、聊天
        Column({ space: 10 }) {
          //大号状态指示
          Row({ space: 12 }) {
            Circle({ width: 28, height: 28 }).fill(this.stateColor())
            Column({ space: 2 }) {
              Text(this.stateText()).fontSize(26).fontWeight(FontWeight.Bold).fontColor(this.stateColor())
              Text(`state=${this.state}  离线队列 ${this.queueSize} 条`).fontSize(13).fontColor('#888888')
            }.alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(12)
          .borderRadius(12)
          .backgroundColor('#F5F6F8')

          //地址+连接/断开
          Row({ space: 8 }) {
            TextInput({ text: this.url, placeholder: 'ws://电脑IP:18092/demo' })
              .layoutWeight(1)
              .height(40)
              .onChange((v: string) => {
                this.url = v;
              })
            Button('连接').height(40).onClick(() => {
              this.connect();
            })
            Button('断开').height(40).backgroundColor('#999999').onClick(() => {
              //主动断开后不会再自动重连
              this.ws?.close();
            })
          }.width('100%')

          //演示按钮
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
            this.DemoButton('让服务端踢掉我', '#FA8C16', () => {
              this.addLog('请求服务端主动断开,观察自动重连', '#722ED1');
              let kick: MockCmd = { cmd: 'kick' };
              this.sendCmd(kick);
            })
            this.DemoButton('模拟心跳不回', '#FA8C16', () => {
              this.addLog('服务端20秒内不回任何消息,心跳超时后自动重连', '#722ED1');
              let mute: MockCmd = { cmd: 'mute', ms: 20000 };
              this.sendCmd(mute);
            })
            this.DemoButton('断线时发消息', '#FA8C16', () => {
              this.offlineDemo();
            })
            this.DemoButton('服务端推通知', '#1677FF', () => {
              let notice: MockCmd = { cmd: 'notice', text: '这是一条 type=notice 的推送' };
              this.sendCmd(notice);
            })
            this.DemoButton('发二进制', '#1677FF', () => {
              this.sendBinary();
            })
          }.width('100%')

          //聊天区
          List({ space: 8, scroller: this.chatScroller }) {
            ForEach(this.chats, (item: ChatLine) => {
              ListItem() {
                Column({ space: 2 }) {
                  Text(item.text)
                    .fontSize(15)
                    .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                    .borderRadius(10)
                    .backgroundColor(item.mine ? '#95EC69' : '#FFFFFF')
                  Text(item.tag).fontSize(11).fontColor('#999999')
                }
                .width('100%')
                .alignItems(item.mine ? HorizontalAlign.End : HorizontalAlign.Start)
              }
            }, (item: ChatLine) => `${item.id}_${item.tag}`)
          }
          .layoutWeight(1)
          .width('100%')
          .padding(10)
          .borderRadius(12)
          .backgroundColor('#EDEDED')

          //输入框
          Row({ space: 8 }) {
            TextInput({ text: this.input, placeholder: '输入聊天内容,断线时发送会进入离线队列' })
              .layoutWeight(1)
              .height(40)
              .onChange((v: string) => {
                this.input = v;
              })
            Button('发送').height(40).onClick(() => {
              let text = this.input;
              this.input = '';
              this.sendChat(text);
            })
          }.width('100%')
        }
        .layoutWeight(1)
        .height('100%')

        //右侧:实时日志
        Column({ space: 6 }) {
          Row() {
            Text('实时日志').fontSize(16).fontWeight(FontWeight.Medium).layoutWeight(1)
            Text('清空').fontSize(14).fontColor('#1677FF').onClick(() => {
              this.logs = [];
            })
          }.width('100%')

          List({ space: 4 }) {
            ForEach(this.logs, (item: LogLine) => {
              ListItem() {
                Text(`${item.time}  ${item.text}`).fontSize(13).fontColor(item.color)
              }
            }, (item: LogLine) => item.id.toString())
          }
          .layoutWeight(1)
          .width('100%')
        }
        .layoutWeight(1)
        .height('100%')
        .padding(12)
        .borderRadius(12)
        .backgroundColor('#FAFAFA')
      }
      .padding(12)
      .width('100%')
      .height('100%')
    }
    .title('efSocket 长连接')
  }
}
