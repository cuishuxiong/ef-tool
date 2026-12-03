/**
 * 3.0 新功能回归(P3)。结果输出到 hilog(tag: EFVERIFY)
 */
import {
  efRcp, EfRcp, efRcpClientApi, EfRcpClientApi, efRcpConfig, EfRcpResponse, efAxiosParams, efClientApi, Logger
} from '@yunkss/eftool';
import { rcp } from '@kit.RemoteCommunicationKit';
import { requestInWorker } from './RcpWorker';
import { taskpool } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';

class EchoRow {
  method?: string;
  headers?: Record<string, string>;
  query?: Record<string, string>;
  body?: Record<string, Object>;
}

class EchoDTO {
  dataRow?: EchoRow;
}

class ExtraInterceptor implements rcp.Interceptor {
  static lastTag: string = '';

  async intercept(context: rcp.RequestContext, next: rcp.RequestHandler): Promise<rcp.Response> {
    const extra = efRcpConfig.getExtra(context.request);
    ExtraInterceptor.lastTag = extra ? String(extra['tag']) : '';
    return next.handle(context);
  }
}

export class P3Regression {
  private static lines: string[] = [];
  private static failed: number = 0;

  private static check(name: string, ok: boolean, detail: string = ''): void {
    const text = `${ok ? 'PASS' : 'FAIL'} ${name} ${ok ? '' : detail.slice(0, 160)}`;
    if (!ok) {
      P3Regression.failed++;
    }
    P3Regression.lines.push(text);
    hilog.info(0x0000, 'EFVERIFY', '%{public}s', text);
  }

  private static brief<E>(res: EfRcpResponse<E>): string {
    return `status=${res.statusCode} data=${JSON.stringify(res.data)} err=${res.error?.code}:${res.error?.message}`;
  }

  static async run(baseURL: string): Promise<string> {
    P3Regression.lines = [];
    P3Regression.failed = 0;
    efRcp.setBaseURL(baseURL).enableLogInterceptor().addCustomInterceptors([new ExtraInterceptor()])
      .disableLoading().create();

    // ICO78J: 拦截器拿到自定义参数
    let extraParam = new efRcpConfig.requestBaseParams();
    extraParam.url = '/api/test/bool/true';
    let extra: Record<string, Object> = { 'tag': 'p3-extra' };
    extraParam.extra = extra;
    await efRcpClientApi.get<boolean>(extraParam);
    P3Regression.check('拦截器获取extra', ExtraInterceptor.lastTag === 'p3-extra', ExtraInterceptor.lastTag);

    // IB0IZJ: 多实例互不影响
    const other = EfRcp.newInstance().setBaseURL('http://127.0.0.1:1').create();
    const otherApi = new EfRcpClientApi(other);
    const rOther = await otherApi.get<boolean>({ url: '/api/test/bool/true', loading: false });
    const rMain = await efRcpClientApi.get<boolean>({ url: '/api/test/bool/true' });
    P3Regression.check('多实例独立baseURL', rOther.error !== undefined && rMain.data === true,
      `${P3Regression.brief(rOther)} | ${P3Regression.brief(rMain)}`);

    // ICG58C: @Concurrent 子线程请求
    let worker = '';
    try {
      worker = await taskpool.execute(requestInWorker, baseURL) as string;
    } catch (e) {
      worker = '异常 ' + JSON.stringify(e);
    }
    P3Regression.check('@Concurrent子线程请求', worker.startsWith('data=true status=200'), worker);

    // IBZMWF: deleteForm
    let delParam = new efRcpConfig.requestBaseParams();
    delParam.url = '/api/test/echo';
    let delQuery: Record<string, Object> = { 'k': 'v' };
    delParam.query = delQuery;
    const rDel = await efRcpClientApi.deleteForm<EchoDTO>(delParam);
    P3Regression.check('deleteForm', rDel.data?.dataRow?.method === 'DELETE' && rDel.data?.dataRow?.body?.['k'] === 'v',
      JSON.stringify(rDel.data));

    // ID4AVC: 忽略 null 参数
    efRcp.ignoreNullParams(true);
    let nullParam = new efRcpConfig.requestBaseParams();
    nullParam.url = '/api/test/echo';
    let nullQuery: Record<string, Object | null> = { 'a': 1, 'b': null };
    nullParam.query = nullQuery;
    let urlParams: Record<string, Object> = { 'p': 'x' };
    nullParam.params = urlParams;
    const rNull = await efRcpClientApi.post<EchoDTO>(nullParam);
    efRcp.ignoreNullParams(false);
    const nb = rNull.data?.dataRow?.body;
    P3Regression.check('忽略null参数', nb !== undefined && nb['a'] === 1 && !Object.keys(nb).includes('b'), JSON.stringify(nb));

    // ICYHCL: 单次请求超时
    let tParam = new efRcpConfig.requestBaseParams();
    tParam.url = '/api/test/slow/2000';
    let tOut = new efRcpConfig.timeout();
    tOut.transferMs = 500;
    tParam.timeout = tOut;
    const rTimeout = await efRcpClientApi.get<Object>(tParam);
    P3Regression.check('单次请求超时', rTimeout.error !== undefined && rTimeout.data === undefined,
      P3Regression.brief(rTimeout));

    // IBNDI0: 单次请求代理(no-proxy)
    let pParam = new efRcpConfig.requestBaseParams();
    pParam.url = '/api/test/bool/true';
    pParam.proxy = 'no-proxy';
    const rProxy = await efRcpClientApi.get<boolean>(pParam);
    P3Regression.check('单次请求代理no-proxy', rProxy.data === true, P3Regression.brief(rProxy));

    // ICYKZC: 开始下载时拿到文件大小
    let startSize = 0;
    let dParam = new efRcpConfig.downloadParams();
    dParam.url = '/api/eftool/download/p3.png';
    dParam.fileName = 'dl/p3.png';
    dParam.onStart = (total: number) => {
      startSize = total;
    };
    const rDl = await efRcpClientApi.downloadFile(dParam);
    P3Regression.check('下载onStart文件大小', startSize === 4351 && rDl.data !== undefined, `start=${startSize} ${P3Regression.brief(rDl)}`);

    // ICTE5E / IAUKF9: axios 动态公共头、单接口关闭、统一预处理
    efAxiosParams.baseURL = baseURL;
    efAxiosParams.isLoading = false;
    efAxiosParams.isLogger = false;
    efAxiosParams.headersProvider = () => {
      let h: Record<string, Object> = { 'x-dynamic': 'dyn-1' };
      return h;
    };
    const a1 = await efClientApi.get<EchoDTO>({ url: '/api/test/echo' }) as EchoDTO;
    const a2 = await efClientApi.get<EchoDTO>({ url: '/api/test/echo', ignoreCommonHeaders: true }) as EchoDTO;
    P3Regression.check('axios动态公共头/单接口关闭',
      a1.dataRow?.headers?.['x-dynamic'] === 'dyn-1' && a2.dataRow?.headers?.['x-dynamic'] === undefined,
      `${JSON.stringify(a1.dataRow?.headers?.['x-dynamic'])} ${JSON.stringify(a2.dataRow?.headers?.['x-dynamic'])}`);
    efAxiosParams.headersProvider = undefined;
    efAxiosParams.responseHandler = (data: Object) => {
      let wrapped: Record<string, Object> = { 'handled': true, 'raw': data };
      return wrapped;
    };
    const a3 = await efClientApi.get<Record<string, Object>>({ url: '/api/test/bool/true' }) as Record<string, Object>;
    efAxiosParams.responseHandler = undefined;
    P3Regression.check('axios统一预处理', a3['handled'] === true && a3['raw'] === true, JSON.stringify(a3));

    // IAREKS: 超长日志分段
    Logger.init('EFVERIFY_LOG');
    Logger.info('x'.repeat(2500));
    P3Regression.check('Logger超长分段(见日志EFVERIFY_LOG)', true);

    const summary = `P3回归 ${P3Regression.lines.length - P3Regression.failed}/${P3Regression.lines.length} 通过`;
    hilog.info(0x0000, 'EFVERIFY', '%{public}s', summary);
    return summary + '\n' + P3Regression.lines.join('\n');
  }
}
