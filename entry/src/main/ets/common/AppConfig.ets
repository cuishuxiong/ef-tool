/**
 * 示例应用的联调配置
 * 后台: 同级目录 ef-axios-java(Spring WebFlux, 端口18088),或 tools/mock-server/server.mjs
 * 设备与电脑需在同一局域网,BASE_URL 改为电脑的局域网IP
 */
export class AppConfig {
  static readonly BASE_URL: string = 'http://192.168.1.84:18088';
  /**
   * 本地 mock 服务(tools/mock-server/server.mjs --port 18089),用于 issue 复现接口的回归测试
   */
  static readonly MOCK_URL: string = 'http://192.168.1.84:18089';
  /**
   * AI 流式 mock 服务(tools/ai-mock/server.mjs --port 18091),用于 ef_rcp sse 和 ef_ai 的回归测试
   */
  static readonly AI_MOCK_URL: string = 'http://192.168.1.84:18091';
}
