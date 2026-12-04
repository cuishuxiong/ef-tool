/**
 * @Author csx
 * @DateTime 2026/12/04
 * @TODO AiPage efAi 大模型对话演示:流式逐字输出、思考模型、多轮会话、停止生成、token 用量、中文错误提示
 * @Use 本地模拟:电脑上先运行 node tools/ai-mock/server.mjs(不需要 Key),AppConfig.AI_MOCK_URL 改成电脑的局域网IP
 *      DeepSeek:启动时传入 hdc shell aa start -a EntryAbility -b com.yunkss.csx.tool --ps dsKey <Key>,
 *               或在页面上临时输入 Key。Key 只放内存,不落盘、不打日志
 */
import { EfAi, EfAiReply, EfAiSession, EfAiTask, EfStreamText } from '@yunkss/ef_ai';
import { EfRcpError } from '@yunkss/ef_rcp';
import { AppConfig } from '../common/AppConfig';
import { KeyboardAvoidMode } from '@kit.ArkUI';

/**
 * 一条聊天消息(@ObservedV2 + @Trace,流式追加内容时界面自动刷新)
 */
@ObservedV2
class ChatItem {
  id: number;
  isUser: boolean;
  /** 回答内容 */
  @Trace text: string = '';
  /** 思考过程(思考模型才有) */
  @Trace reasoning: string = '';
  /** 是否展开思考过程 */
  @Trace showReasoning: boolean = true;
  /** 是否生成中 */
  @Trace generating: boolean = false;
  /** 是否出错 */
  @Trace error: boolean = false;
  /** 底部小字:token 用量 / 已停止 */
  @Trace tip: string = '';

  constructor(id: number, isUser: boolean, text: string) {
    this.id = id;
    this.isUser = isUser;
    this.text = text;
  }
}

@ComponentV2
export struct AiPage {
  /** false 本地模拟,true DeepSeek */
  @Local useDeepSeek: boolean = false;
  /** false 普通对话模型,true 思考模型 */
  @Local useReasoner: boolean = false;
  @Local items: ChatItem[] = [];
  @Local question: string = '';
  @Local generating: boolean = false;
  /** Key 来源:启动参数 / 手动输入 */
  @Local keySource: string = '';
  /** 本次会话累计 token */
  @Local totalTokens: number = 0;
  /** DeepSeek Key,只放内存 */
  private apiKey: string = '';
  private keyDraft: string = '';
  private ai?: EfAi;
  private session?: EfAiSession;
  private task?: EfAiTask;
  private scroller: Scroller = new Scroller();
  private nextId: number = 0;

  aboutToAppear(): void {
    //0.键盘弹出时压缩页面高度(默认是整页上移,会把顶部按钮顶出屏幕)
    this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    //1.启动参数传入的 Key(见 EntryAbility),只在内存
    const key = AppStorage.get<string>('dsKey');
    if (key) {
      this.apiKey = key;
      this.keySource = '启动参数';
    }
    //2.创建客户端和会话
    this.newSession();
  }

  aboutToDisappear(): void {
    //离开页面时停止生成
    this.task?.cancel();
    this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.OFFSET);
  }

  /**
   * 创建客户端和多轮会话(切换模式、换 Key、清空会话时调用)
   */
  private newSession(): void {
    this.task?.cancel();
    if (this.useDeepSeek) {
      //DeepSeek:只需要 apiKey,地址和模型都有默认值
      this.ai = EfAi.create({ apiKey: this.apiKey });
    } else {
      //本地模拟:指向 tools/ai-mock,Key 固定为 sk-mock
      this.ai = EfAi.create({ apiKey: 'sk-mock', baseURL: AppConfig.AI_MOCK_URL + '/v1' });
    }
    //会话会自动保存历史,最多保留最近 10 轮
    this.session = this.ai.session({ system: '你是鸿蒙开发助手,回答简洁', maxRounds: 10 });
    this.items = [];
    this.totalTokens = 0;
    this.generating = false;
  }

  /**
   * 当前模型
   */
  private model(): string {
    if (this.useDeepSeek) {
      return this.useReasoner ? 'deepseek-reasoner' : 'deepseek-chat';
    }
    return this.useReasoner ? 'mock-demo-reasoner' : 'mock-demo-chat';
  }

  /**
   * 发送问题:session.sendStream 会自动带上前面的对话,边生成边回调
   */
  private send(): void {
    const text = this.question.trim();
    if (!text || this.generating || !this.session) {
      return;
    }
    //1.界面上先放问题和一个空的回答气泡
    this.question = '';
    this.getUIContext().getFocusController().clearFocus();
    const answer = new ChatItem(this.nextId++, false, '');
    answer.generating = true;
    this.items.push(new ChatItem(this.nextId++, true, text), answer);
    this.generating = true;
    this.scrollToEnd();
    //2.流式发送,回调里更新回答气泡
    this.task = this.session.sendStream(text, {
      onReasoning: (delta: string, full: string): void => {
        answer.reasoning = full;
        this.scrollToEnd();
      },
      onDelta: (delta: string, full: string): void => {
        answer.text = full;
        this.scrollToEnd();
      },
      onDone: (reply: EfAiReply): void => {
        answer.generating = false;
        this.generating = false;
        //回答完自动收起思考过程
        answer.showReasoning = false;
        if (reply.finishReason === 'cancel') {
          answer.tip = '已停止生成';
        } else if (reply.usage) {
          const u = reply.usage;
          answer.tip = `${reply.model} · 输入 ${u.promptTokens} · 输出 ${u.completionTokens}` +
            (u.reasoningTokens > 0 ? `(思考 ${u.reasoningTokens})` : '') + ` · 合计 ${u.totalTokens} tokens`;
          this.totalTokens += u.totalTokens;
        }
      },
      onError: (err: EfRcpError): void => {
        //err.message 已是中文提示,如:apiKey 无效或已过期,请检查 EfAi.create 中的 apiKey
        answer.generating = false;
        this.generating = false;
        answer.error = true;
        answer.text = err.message;
        answer.tip = `错误码 ${err.code}`;
      }
    }, { model: this.model() });
  }

  /**
   * 滚到最新消息
   */
  private scrollToEnd(): void {
    setTimeout((): void => this.scroller.scrollEdge(Edge.Bottom), 0);
  }

  build() {
    NavDestination() {
      Column({ space: 10 }) {
        //1.模式、模型、清空会话
        Row({ space: 12 }) {
          Segment({
            left: '本地模拟', right: 'DeepSeek', rightOn: this.useDeepSeek,
            onPick: (right: boolean): void => {
              if (this.useDeepSeek !== right) {
                this.useDeepSeek = right;
                this.newSession();
              }
            }
          })
          Segment({
            left: this.useDeepSeek ? 'deepseek-chat' : '对话模型', right: this.useDeepSeek ? 'deepseek-reasoner' : '思考模型',
            rightOn: this.useReasoner,
            onPick: (right: boolean): void => {
              //切换模型不影响历史,下一条消息生效
              this.useReasoner = right;
            }
          })
          Blank()
          Button('清空会话')
            .fontSize(14)
            .height(32)
            .backgroundColor('#F1F3F5')
            .fontColor('#182431')
            .enabled(!this.generating)
            .onClick(() => this.newSession())
            .id('aiClear')
        }
        .width('100%')

        //2.DeepSeek 模式下的 Key:启动参数传入或临时输入,只放内存
        if (this.useDeepSeek) {
          Row({ space: 8 }) {
            TextInput({ placeholder: this.keySource ? `已使用${this.keySource}的 Key,可输入新的替换` : '输入 DeepSeek Key(只放内存,不保存)' })
              .type(InputType.Password)
              .height(36)
              .layoutWeight(1)
              .onChange((value: string) => this.keyDraft = value)
            Button('使用')
              .height(36)
              .onClick(() => {
                if (this.keyDraft.trim()) {
                  this.apiKey = this.keyDraft.trim();
                  this.keySource = '手动输入';
                  this.newSession();
                }
              })
          }
          .width('100%')
        }

        Text(`模型 ${this.model()} · 本次会话共 ${this.totalTokens} tokens` +
          (this.useDeepSeek ? ` · Key:${this.keySource ? this.keySource : '未设置'}` : ' · 连接 tools/ai-mock'))
          .fontSize(12)
          .fontColor('#888888')
          .width('100%')

        //3.消息列表
        if (this.items.length === 0) {
          Column({ space: 8 }) {
            Text('有什么可以帮你?').fontSize(20).fontWeight(FontWeight.Medium)
            Text('流式逐字输出 · 思考模型显示思考过程 · 自动带上前面的对话').fontSize(13).fontColor('#888888')
          }
          .justifyContent(FlexAlign.Center)
          .layoutWeight(1)
        } else {
          List({ space: 14, scroller: this.scroller }) {
            ForEach(this.items, (item: ChatItem) => {
              ListItem() {
                ChatBubble({ item: item })
              }
            }, (item: ChatItem) => item.id.toString())
          }
          .width('100%')
          .layoutWeight(1)
          .id('aiList')
        }

        //4.输入框和发送/停止
        Row({ space: 8 }) {
          TextInput({ text: this.question, placeholder: '输入问题,回车发送' })
            .height(44)
            .layoutWeight(1)
            .onChange((value: string) => this.question = value)
            .onSubmit(() => this.send())
            .id('aiInput')
          Button(this.generating ? '停止' : '发送')
            .height(44)
            .width(88)
            .backgroundColor(this.generating ? '#E84026' : '#0A59F7')
            .onClick(() => {
              if (this.generating) {
                //停止生成:已生成的内容保留,onDone 的 finishReason 为 cancel
                this.task?.cancel();
              } else {
                this.send();
              }
            })
            .id('aiSend')
        }
        .width('100%')
      }
      .padding(16)
      .width('100%')
      .height('100%')
    }
    .title('efAi 大模型对话')
  }
}

/**
 * 聊天气泡:用户靠右,AI 用 EfStreamText 流式显示(scrollable: false 让高度跟随内容)
 */
@ComponentV2
struct ChatBubble {
  @Require @Param item: ChatItem;

  build() {
    if (this.item.isUser) {
      Row() {
        Blank()
        Text(this.item.text)
          .fontSize(16)
          .fontColor(Color.White)
          .padding(12)
          .borderRadius(16)
          .backgroundColor('#0A59F7')
          .constraintSize({ maxWidth: '80%' })
      }
      .width('100%')
    } else {
      Column({ space: 6 }) {
        //思考过程,可折叠
        if (this.item.reasoning) {
          Text(`${this.item.generating && !this.item.text ? '思考中' : '思考过程'}(${this.item.reasoning.length}字) ${this.item.showReasoning ? '收起 ▾' : '展开 ▸'}`)
            .fontSize(13)
            .fontColor('#0A59F7')
            .onClick(() => this.item.showReasoning = !this.item.showReasoning)
        }
        EfStreamText({
          text: this.item.text,
          reasoning: this.item.showReasoning ? this.item.reasoning : '',
          generating: this.item.generating,
          fontColor: this.item.error ? '#E84026' : '#182431',
          scrollable: false
        })
          .width('90%')
          .borderRadius(16)
          .backgroundColor(this.item.error ? '#FDECEA' : '#F1F3F5')
        if (this.item.tip) {
          Text(this.item.tip).fontSize(12).fontColor('#999999')
        }
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
    }
  }
}

/**
 * 两段式选择按钮
 */
@ComponentV2
struct Segment {
  @Param left: string = '';
  @Param right: string = '';
  @Param rightOn: boolean = false;
  @Event onPick: (right: boolean) => void = (right: boolean): void => {
  };

  build() {
    Row() {
      //注意:@Builder 按值传参时不会随状态刷新,所以直接写两个 Text
      Text(this.left)
        .fontSize(14)
        .padding({ left: 14, right: 14, top: 6, bottom: 6 })
        .borderRadius(16)
        .fontColor(this.rightOn ? '#182431' : Color.White)
        .backgroundColor(this.rightOn ? Color.Transparent : '#0A59F7')
        .onClick((): void => this.onPick(false))
      Text(this.right)
        .fontSize(14)
        .padding({ left: 14, right: 14, top: 6, bottom: 6 })
        .borderRadius(16)
        .fontColor(this.rightOn ? Color.White : '#182431')
        .backgroundColor(this.rightOn ? '#0A59F7' : Color.Transparent)
        .onClick((): void => this.onPick(true))
    }
    .padding(2)
    .borderRadius(18)
    .backgroundColor('#E9ECEF')
  }
}
