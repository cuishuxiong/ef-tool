/**
 * ef_axios 回归用例(IBVT5M/IBF46L loading计数、错误码)。结果输出到 hilog(tag: EFVERIFY)
 * loading 窗口是否残留需在命令行用 devecocli ui window list 确认
 */
import { efAxios, efAxiosParams, efClientApi, EfAxiosError } from '@yunkss/eftool';
import { AxiosError, AxiosResponse } from '@ohos/axios';
import { hilog } from '@kit.PerformanceAnalysisKit';

export class AxiosRegression {
  private static lines: string[] = [];
  private static failed: number = 0;

  private static check(name: string, ok: boolean, detail: string = ''): void {
    const text = `${ok ? 'PASS' : 'FAIL'} ${name} ${ok ? '' : detail.slice(0, 160)}`;
    if (!ok) {
      AxiosRegression.failed++;
    }
    AxiosRegression.lines.push(text);
    hilog.info(0x0000, 'EFVERIFY', '%{public}s', text);
  }

  private static desc(res: Object | EfAxiosError): string {
    if (res instanceof EfAxiosError) {
      return `EfAxiosError code=${res.code} axiosCode=${res.axiosCode} data=${JSON.stringify(res.data)}`;
    }
    return JSON.stringify(res);
  }

  static async run(baseURL: string): Promise<string> {
    AxiosRegression.lines = [];
    AxiosRegression.failed = 0;
    efAxiosParams.baseURL = baseURL;
    efAxiosParams.isLoading = true;
    efAxiosParams.isLogger = false;

    const r404 = await efClientApi.get<Object>({ url: '/api/test/status/404' });
    AxiosRegression.check('404错误码', r404 instanceof EfAxiosError && r404.code === 404 && r404.data !== undefined,
      AxiosRegression.desc(r404));
    const r500 = await efClientApi.post<Object, Object>({ url: '/api/test/status/500', query: { 'a': 1 } as Record<string, Object> });
    AxiosRegression.check('500错误码', r500 instanceof EfAxiosError && r500.code === 500, AxiosRegression.desc(r500));
    const rDead = await efClientApi.get<Object>({ url: '/none', baseUrl: 'http://127.0.0.1:1' });
    AxiosRegression.check('连接失败返回网络错误码', rDead instanceof EfAxiosError && rDead.code !== 0 && rDead.data === undefined,
      AxiosRegression.desc(rDead));
    const ok = await efClientApi.get<Object>({ url: '/api/test/bool/true' });
    AxiosRegression.check('正常请求', ok === true, AxiosRegression.desc(ok));

    // 并发 + loading
    const all = await Promise.all([
      efClientApi.get<Object>({ url: '/api/test/slow/300' }),
      efClientApi.get<Object>({ url: '/api/test/slow/700' }),
      efClientApi.get<Object>({ url: '/api/test/status/500' })
    ]);
    AxiosRegression.check('并发请求', !(all[0] instanceof EfAxiosError) && all[2] instanceof EfAxiosError,
      JSON.stringify(all));
    // 请求过程中关闭 isLoading,loading 仍应被关闭
    const pending = efClientApi.get<Object>({ url: '/api/test/slow/500' });
    efAxiosParams.isLoading = false;
    await pending;
    efAxiosParams.isLoading = true;
    // 拦截器中加密抛异常(无效的SM2公钥),loading 应被关闭
    efAxiosParams.isAllEncrypt = true;
    efAxiosParams.sm2PubKey = 'invalid';
    const enc = await efClientApi.post<Object, Object>({ url: '/api/test/echo', query: { 'a': 1 } as Record<string, Object> });
    efAxiosParams.isAllEncrypt = false;
    efAxiosParams.sm2PubKey = '';
    AxiosRegression.check('加密异常返回错误', enc instanceof EfAxiosError, AxiosRegression.desc(enc));
    // 之后的请求 loading 仍能正常显示和关闭
    const after = await efClientApi.get<Object>({ url: '/api/test/slow/300' });
    AxiosRegression.check('异常后再次请求', !(after instanceof EfAxiosError), AxiosRegression.desc(after));

    // IJNBPX: README 中的自定义响应拦截器示例
    let saw401 = false;
    const interceptorId = efAxios.interceptors.response.use((response: AxiosResponse) => {
      const body = response.data as Record<string, Object>;
      if (body && typeof body === 'object' && body['code'] !== undefined && body['code'] !== 200) {
        return Promise.reject(new Error(String(body['msg'] ?? '业务处理失败')));
      }
      return response;
    }, (error: AxiosError) => {
      if (error.response?.status === 401) {
        saw401 = true;
      }
      return Promise.reject(error);
    });
    const biz = await efClientApi.get<Object>({ url: '/api/test/bizcode/500' });
    const r401 = await efClientApi.get<Object>({ url: '/api/test/status/401' });
    const normal = await efClientApi.get<Object>({ url: '/api/test/slow/10' });
    efAxios.interceptors.response.eject(interceptorId);
    AxiosRegression.check('自定义响应拦截器(IJNBPX)',
      biz instanceof EfAxiosError && biz.message === '业务异常(mock)' && r401 instanceof EfAxiosError &&
        r401.code === 401 && saw401 && !(normal instanceof EfAxiosError),
      `${AxiosRegression.desc(biz)} | ${AxiosRegression.desc(r401)} saw401=${saw401} | ${AxiosRegression.desc(normal)}`);

    const summary = `axios回归 ${AxiosRegression.lines.length - AxiosRegression.failed}/${AxiosRegression.lines.length} 通过`;
    hilog.info(0x0000, 'EFVERIFY', '%{public}s', summary);
    return summary + '\n' + AxiosRegression.lines.join('\n');
  }
}
