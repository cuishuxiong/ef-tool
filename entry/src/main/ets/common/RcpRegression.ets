/**
 * ef_rcp 回归用例,对应 tools/mock-server/server.mjs 中的 issue 复现接口。
 * 结果同时输出到 hilog(tag: EFVERIFY),便于命令行抓取。
 */
import { efRcp, efRcpClientApi, efRcpConfig, EfRcpResponse, EfContext, EfRcp, EfRcpClientApi } from '@yunkss/eftool';
import fs from '@ohos.file.fs';
import { hilog } from '@kit.PerformanceAnalysisKit';

class EchoRow {
  method?: string;
  headers?: Record<string, string>;
  query?: Record<string, string>;
  body?: Record<string, Object>;
}

class EchoDTO {
  success?: boolean;
  msg?: string;
  dataRow?: EchoRow;
}

export class RcpRegression {
  private static lines: string[] = [];
  private static failed: number = 0;

  private static check(name: string, ok: boolean, detail: string): void {
    const text = `${ok ? 'PASS' : 'FAIL'} ${name} ${detail.slice(0, 160)}`;
    if (!ok) {
      RcpRegression.failed++;
    }
    RcpRegression.lines.push(text);
    hilog.info(0x0000, 'EFVERIFY', '%{public}s', text);
  }

  private static brief<E>(res: EfRcpResponse<E>): string {
    return `status=${res.statusCode} data=${JSON.stringify(res.data)} err=${res.error ? res.error.code + ':' + res.error.message : ''}`;
  }

  private static json(value: Object | null | undefined): string {
    return JSON.stringify(value) ?? 'undefined';
  }

  /**
   * 私信反馈: addCodeEvent 设置 businessCodeName 为 status_code(数字) 时不回调;
   * 以及 create() 之后再添加拦截器/公共头是否生效
   */
  private static async codeEventCases(baseURL: string): Promise<void> {
    let sysCode: Object | null = null;
    let busCode: Object | null = null;
    const inst = EfRcp.newInstance().setBaseURL(baseURL).enableLogInterceptor(true)
      .addCodeEvent({
        businessCodeName: 'status_code', listener: (s: Object | null, b: Object | null) => {
          sysCode = s;
          busCode = b;
        }
      })
      .create();
    const api = new EfRcpClientApi(inst);
    await api.get<Object>({ url: '/api/test/statuscode/401' });
    RcpRegression.check('addCodeEvent status_code数字', sysCode === 200 && busCode === 401,
      `sys=${RcpRegression.json(sysCode)} bus=${RcpRegression.json(busCode)}`);
    sysCode = null;
    busCode = null;
    await api.get<Object>({ url: '/api/test/status/500' });
    RcpRegression.check('addCodeEvent 非2xx', sysCode === 500 && busCode === null,
      `sys=${RcpRegression.json(sysCode)} bus=${RcpRegression.json(busCode)}`);

    // create 之后再加: 观察是否生效(只记录,不计入通过率)
    let lateCode: Object | null = null;
    const late = EfRcp.newInstance().setBaseURL(baseURL).create();
    late.addCodeEvent({
      businessCodeName: 'status_code', listener: (s: Object | null, b: Object | null) => {
        lateCode = b;
      }
    }).addCommonHeaders({ 'x-late': 'yes' });
    const lateApi = new EfRcpClientApi(late);
    await lateApi.get<Object>({ url: '/api/test/statuscode/402' });
    let rLate = await lateApi.post<EchoDTO>({ url: '/api/test/echo', query: { a: 1 } });
    const lateHeader = rLate.data?.dataRow?.headers?.['x-late'] ?? '';
    hilog.info(0x0000, 'EFVERIFY', '%{public}s',
      `INFO create之后再设置: codeEvent回调=${RcpRegression.json(lateCode)} 公共头x-late=${lateHeader}`);
    // 其他配置在 create 之后修改是否生效(只记录)
    const probe = EfRcp.newInstance().setBaseURL('http://127.0.0.1:1').create();
    probe.setBaseURL(baseURL).addCommonCookies({ 'late_cookie': '1' })
      .setTimeOut({ connectMs: 3000, transferMs: 300 });
    const probeApi = new EfRcpClientApi(probe);
    const rProbe = await probeApi.post<EchoDTO>({ url: '/api/test/echo', query: { a: 1 } });
    const rSlow = await probeApi.get<Object>({ url: '/api/test/slow/1500' });
    hilog.info(0x0000, 'EFVERIFY', '%{public}s',
      `INFO create之后再设置: setBaseURL=${rProbe.error ? '不生效' : '生效'} cookie=${rProbe.data?.dataRow?.headers?.['cookie'] ?? ''} ` +
        `setTimeOut=${rSlow.error ? '生效' : '不生效'}`);
    // 重新 create 后应生效
    late.create();
    lateCode = null;
    await lateApi.get<Object>({ url: '/api/test/statuscode/403' });
    rLate = await lateApi.post<EchoDTO>({ url: '/api/test/echo', query: { a: 1 } });
    RcpRegression.check('重新create后生效', lateCode === 403 && rLate.data?.dataRow?.headers?.['x-late'] === 'yes',
      `code=${RcpRegression.json(lateCode)} header=${rLate.data?.dataRow?.headers?.['x-late']}`);
  }

  static async run(baseURL: string): Promise<string> {
    RcpRegression.lines = [];
    RcpRegression.failed = 0;
    let lastBizCode: Object | null = null;
    efRcp.setBaseURL(baseURL)
      .enableLogInterceptor()
      .enableLogInterceptor()
      .addBusinessCodeEvent({
        businessCodeName: 'code', listener: (code: Object | null) => {
          lastBizCode = code;
        }
      })
      .disableLoading()
      .create();

    // IJS9NC: 非2xx必须是error
    let r404 = await efRcpClientApi.get<Object>({ url: '/api/test/status/404' });
    RcpRegression.check('404->error', r404.error?.code === 404 && r404.data === undefined && r404.statusCode === 404,
      RcpRegression.brief(r404));
    let r500 = await efRcpClientApi.post<Object>({ url: '/api/test/status/500', query: { a: 1 } });
    RcpRegression.check('500->error', r500.error?.code === 500 && r500.data === undefined, RcpRegression.brief(r500));
    // IB7M8Q: 布尔
    let rFalse = await efRcpClientApi.get<boolean>({ url: '/api/test/bool/false' });
    RcpRegression.check('bool false', rFalse.data === false && !rFalse.error, RcpRegression.brief(rFalse));
    let rTrue = await efRcpClientApi.get<boolean>({ url: '/api/test/bool/true' });
    RcpRegression.check('bool true', rTrue.data === true && !rTrue.error, RcpRegression.brief(rTrue));
    // IB97XV: 204
    let r204 = await efRcpClientApi.delete<Object>({ url: '/api/test/nocontent' });
    RcpRegression.check('204 no content', r204.statusCode === 204 && !r204.error && r204.data === undefined,
      RcpRegression.brief(r204));
    // IAR6DL: text/plain
    let rText = await efRcpClientApi.get<string>({ url: '/api/test/text' });
    RcpRegression.check('text/plain', rText.data === 'plain text from eftool mock', RcpRegression.brief(rText));
    // IBWAWF: 数字业务码
    lastBizCode = null;
    await efRcpClientApi.get<Object>({ url: '/api/test/bizcode/1001' });
    RcpRegression.check('numeric biz code', lastBizCode === 1001, RcpRegression.json(lastBizCode));
    // IB8T89: params + body 同时传
    let echoParam = new efRcpConfig.requestBaseParams();
    echoParam.url = '/api/test/echo';
    let urlParams: Record<string, Object> = { 'p': '中 文&x' };
    echoParam.params = urlParams;
    let bodyMap: Record<string, Object> = { 'name': 'eftool', 'list': [1, 2] };
    echoParam.query = bodyMap;
    let rEcho = await efRcpClientApi.post<EchoDTO>(echoParam);
    let row = rEcho.data?.dataRow;
    RcpRegression.check('post params+body', row?.query?.['p'] === '中 文&x' && row?.body?.['name'] === 'eftool',
      row ? RcpRegression.json(row) : RcpRegression.brief(rEcho));
    // 同一个参数对象重复使用,url不能累加
    let reuseParam = new efRcpConfig.requestBaseParams();
    reuseParam.url = '/api/test/echo';
    let reuseQuery: Record<string, Object> = { 'a': 1 };
    reuseParam.query = reuseQuery;
    reuseParam.isParams = true;
    await efRcpClientApi.post<EchoDTO>(reuseParam);
    let rReuse = await efRcpClientApi.post<EchoDTO>(reuseParam);
    RcpRegression.check('isParams reuse', reuseParam.url === '/api/test/echo' && rReuse.data?.dataRow?.query?.['a'] === '1',
      RcpRegression.json(rReuse.data?.dataRow?.query));
    // IBZS8M: multipart 需要 boundary
    let rMulti = await efRcpClientApi.postMultipartForm<EchoDTO>({
      url: '/api/test/echo', query: { field: 'v1', field2: 'v2' }
    });
    let ct = rMulti.data?.dataRow?.headers?.['content-type'] ?? '';
    RcpRegression.check('multipart boundary', ct.includes('multipart/form-data') && ct.includes('boundary'),
      `ct=${ct} body=${RcpRegression.json(rMulti.data?.dataRow?.body)}`);
    // 表单
    let rForm = await efRcpClientApi.postForm<EchoDTO>({ url: '/api/test/echo', query: { k: 'v' } });
    RcpRegression.check('postForm', rForm.data?.dataRow?.body?.['k'] === 'v', RcpRegression.json(rForm.data?.dataRow));
    // IATRU9: token 透传到下载请求(下载 echo 接口,读取文件内容检查请求头)
    efRcpConfig.token.tokenValue = 'tk-regression';
    let dEcho = await efRcpClientApi.downloadFile({ url: '/api/test/echo', fileName: 'dl/echo.json' });
    efRcpConfig.token.tokenValue = '';
    let echoText = dEcho.data ? fs.readTextSync(dEcho.data) : '';
    RcpRegression.check('download carries token', echoText.includes('"authorization":"tk-regression"'),
      echoText.slice(0, 120));
    // IB573C/IBIVGC: 下载成功返回路径,目录已存在时可重复下载
    let dir = EfContext.getAbilityContext().filesDir;
    let d1 = await efRcpClientApi.downloadFile({ url: '/api/eftool/download/a.png', fileName: 'dl/a.png' });
    let d2 = await efRcpClientApi.downloadFile({ url: '/api/eftool/download/a.png', fileName: 'dl/a.png' });
    let size = d2.data && fs.accessSync(d2.data) ? fs.statSync(d2.data).size : -1;
    RcpRegression.check('downloadFile x2', d1.data === `${dir}/dl/a.png` && d2.data === d1.data && size > 0,
      `${RcpRegression.brief(d1)} size=${size}`);
    let progress = 0;
    let ds = await efRcpClientApi.downloadStream({
      url: '/api/eftool/download/b.png', fileName: 'dl/b.png', onProgress: (p: number) => {
        progress = p;
      }
    });
    let sizeS = ds.data && fs.accessSync(ds.data) ? fs.statSync(ds.data).size : -1;
    RcpRegression.check('downloadStream+progress', sizeS > 0 && progress === 100, `${RcpRegression.brief(ds)} size=${sizeS} progress=${progress}`);
    let d404 = await efRcpClientApi.downloadFile({ url: '/api/test/status/404', fileName: 'dl/missing.png' });
    RcpRegression.check('download 404->error', d404.error?.code === 404 && !fs.accessSync(`${dir}/dl/missing.png`),
      RcpRegression.brief(d404));
    // 取消请求
    setTimeout(() => {
      efRcpClientApi.cancel('/api/test/slow/3000');
    }, 300);
    let rCancel = await efRcpClientApi.get<Object>({ url: '/api/test/slow/3000' });
    RcpRegression.check('cancel', rCancel.error !== undefined && rCancel.data === undefined, RcpRegression.brief(rCancel));
    // 连接失败也应返回error而不是抛异常
    let rDead = await efRcpClientApi.get<Object>({ url: 'http://127.0.0.1:1/none' });
    RcpRegression.check('connect fail->error', rDead.error !== undefined, RcpRegression.brief(rDead));
    // 并发 + loading(窗口应最终关闭)
    let all = await Promise.all([
      efRcpClientApi.get<Object>({ url: '/api/test/slow/400', loading: true }),
      efRcpClientApi.get<Object>({ url: '/api/test/slow/800', loading: true }),
      efRcpClientApi.get<Object>({ url: '/api/test/slow/200', loading: true })
    ]);
    RcpRegression.check('concurrent loading', all.every((r) => r.error === undefined), RcpRegression.json(all.map((r) => r.statusCode)));

    await RcpRegression.codeEventCases(baseURL);

    const summary = `rcp回归 ${RcpRegression.lines.length - RcpRegression.failed}/${RcpRegression.lines.length} 通过`;
    hilog.info(0x0000, 'EFVERIFY', '%{public}s', summary);
    return summary + '\n' + RcpRegression.lines.join('\n');
  }
}
