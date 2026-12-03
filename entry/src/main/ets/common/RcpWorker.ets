/**
 * 子线程请求示例(ICG58C)
 * 注意: @Concurrent 函数所在文件会在子线程中加载,这里只能引入 @yunkss/ef_rcp,
 * 不能引入 @yunkss/eftool 总包(会加载 ef_ui 等 UI 模块,子线程中没有 UI 运行时)
 */
import { EfRcp, EfRcpClientApi } from '@yunkss/ef_rcp';

@Concurrent
export async function requestInWorker(baseURL: string): Promise<string> {
  //子线程拿不到主线程的单例,需要自己创建实例
  const inst = EfRcp.newInstance().setBaseURL(baseURL).create();
  const api = new EfRcpClientApi(inst);
  const res = await api.get<boolean>({ url: '/api/test/bool/true' });
  return `data=${res.data} status=${res.statusCode} err=${res.error?.message ?? ''}`;
}
