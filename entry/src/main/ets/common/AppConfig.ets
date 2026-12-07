/**
 * 示例应用的联调配置
 *
 * 运行示例前只需要改这里:把 LAN_HOST 改成你电脑的局域网IP(设备和电脑要在同一个局域网),
 * 然后在仓库根目录执行 zsh tools/dev-services.sh 一键启动本机测试服务(端口18088~18093)。
 * 说明见 README 的「运行示例工程」。
 */
export class AppConfig {
  /**
   * 电脑的局域网IP,请改成你自己的(macOS 可用 ipconfig getifaddr en0 查看)
   */
  static readonly LAN_HOST: string = '192.168.1.84';
  /**
   * 示例页面使用的后台(登录、上传下载等,端口18088)
   */
  static readonly BASE_URL: string = `http://${AppConfig.LAN_HOST}:18088`;
  /**
   * 本地 mock 服务(tools/mock-server/server.mjs --port 18089),用于 issue 复现接口的回归测试
   */
  static readonly MOCK_URL: string = `http://${AppConfig.LAN_HOST}:18089`;
  /**
   * AI 流式 mock 服务(tools/ai-mock/server.mjs --port 18091),用于 ef_rcp sse 和 ef_ai 的回归测试
   */
  static readonly AI_MOCK_URL: string = `http://${AppConfig.LAN_HOST}:18091`;
  /**
   * WebSocket mock 服务(tools/ws-mock,端口18092),用于 ef_socket 的回归测试
   */
  static readonly WS_HOST: string = `ws://${AppConfig.LAN_HOST}:18092`;
  /**
   * ef_secure 加密通道 Java 服务端(tools/ef-secure-java,端口18093)
   */
  static readonly SECURE_URL: string = `http://${AppConfig.LAN_HOST}:18093`;
  /**
   * TLCP(国密HTTPS)测试服务端,部署方式见 docs/TLCP测试部署方案.md
   */
  static readonly TLCP_HOST: string = 'https://192.168.1.66';
}
