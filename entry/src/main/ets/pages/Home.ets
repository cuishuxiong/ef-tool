import { Crypto } from './Crypto';
import { Index } from './Index';
import { KvPage } from './KvPage';
import { RcpPage } from './RcpPage';
import { SocketPage } from './SocketPage';
import { SecurePage } from './SecurePage';
import { Welcome } from './Welcome';
import { AiPage } from './AiPage';

interface DemoEntry {
  title: string;
  desc: string;
  icon: Resource;
  page: string;
}

@Entry
@Component
struct Home {
  /**
   * 创建一个页面栈对象并传入Navigation
   */
  @Provide('NavPathStack') pageStack: NavPathStack = new NavPathStack()
  //当前显示页面
  @State pageName: string = 'RcpPage';
  /**
   * 底部导航
   */
  private demos: DemoEntry[] = [
    { title: 'efRcp', desc: 'rcp 请求、上传下载、拦截器', icon: $r('app.media.close'), page: 'RcpPage' },
    { title: 'efUI', desc: 'Toast/Dialog/Loading/级联等 UI 组件', icon: $r('app.media.ok'), page: 'IndexPage' },
    { title: 'efAxios', desc: 'axios 请求、动态公共头、拦截器', icon: $r('app.media.notice'), page: 'WelcomePage' },
    { title: 'efCrypto', desc: 'AES/SM2/SM4/RSA 等加解密', icon: $r('app.media.dian'), page: 'CryptoPage' },
    { title: 'efAi 大模型对话', desc: '大模型对话:流式输出、思考模型、多轮会话', icon: $r('app.media.info'), page: 'AiPage' },
    { title: 'efSocket 长连接', desc: 'WebSocket 心跳、断线重连、离线队列、按 type 分发', icon: $r('app.media.info'), page: 'SocketPage' },
    { title: 'efSecure 国密安全通信', desc: 'SM2握手、SM4加密、防篡改防重放、TLCP', icon: $r('app.media.ok'), page: 'SecurePage' },
    { title: 'other', desc: 'KV 存储等其它工具', icon: $r('app.media.tips'), page: 'KvPage' },
  ];
  private toolBar: ToolbarItem[] = this.demos.map((item: DemoEntry): ToolbarItem => {
    return {
      value: item.title,
      icon: item.icon,
      action: () => this.open(item.page)
    };
  });

  /**
   * 打开演示页,已在栈中则移到栈顶,避免重复压栈
   */
  private open(page: string): void {
    this.pageName = page;
    this.pageStack.pushPath({ name: page }, { launchMode: LaunchMode.MOVE_TO_TOP_SINGLETON });
  }

  /**
   * 构建页面
   */
  @Builder
  PageMap(name: string) {
    if (name === "RcpPage") {
      RcpPage()
    } else if (name === "KvPage") {
      KvPage()
    } else if (name === "CryptoPage") {
      Crypto()
    } else if (name === "WelcomePage") {
      Welcome()
    } else if (name === "IndexPage") {
      Index()
    } else if (name === "SocketPage") {
      SocketPage()
    } else if (name === "AiPage") {
      AiPage()
    } else if (name === "SecurePage") {
      SecurePage()
    }
  }

  build() {
    Navigation(this.pageStack) {
      List({ space: 12 }) {
        ForEach(this.demos, (item: DemoEntry) => {
          ListItem() {
            Row({ space: 12 }) {
              Image(item.icon).width(28).height(28)
              Column({ space: 4 }) {
                Text(item.title).fontSize(16).fontWeight(FontWeight.Medium)
                Text(item.desc).fontSize(13).fontColor('#888888')
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            }
            .width('100%')
            .padding(16)
            .borderRadius(12)
            .backgroundColor('#F5F6F8')
            .onClick(() => this.open(item.page))
          }
        }, (item: DemoEntry) => item.page)
      }
      .padding({ left: 16, right: 16, top: 8 })
      .width('100%')
      .height('100%')
    }
    .title('eftool 3.1 演示')
    .mode(NavigationMode.Stack)
    .navDestination(this.PageMap)
    .toolbarConfiguration(this.toolBar);
  }
}