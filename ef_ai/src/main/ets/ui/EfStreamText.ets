/**
 Copyright 2026 csx - @yunkss/ef_ai

 Licensed under the Apache License, Version 2.0 (the "License");
 you may not use this file except in compliance with the License.
 You may obtain a copy of the License at

 http://www.apache.org/licenses/LICENSE-2.0

 Unless required by applicable law or agreed to in writing, software
 distributed under the License is distributed on an "AS IS" BASIS,
 WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 See the License for the specific language governing permissions and
 limitations under the License.
 */

/**
 * @Author csx
 * @DateTime 2026/12/04
 * @TODO EfStreamText 流式文本组件:内容追加时自动滚到底部,生成中显示闪烁光标,可显示思考内容
 *  - 用户手动往上翻时不会被强制拉回底部,翻回底部后恢复自动滚动
 *  - 不做 Markdown 渲染,需要时推荐搭配 lv-markdown-in 使用
 * @Use EfStreamText({ text: this.answer, generating: this.generating })
 *      EfStreamText({ text: this.answer, reasoning: this.thinking, generating: this.generating, fontSize: 16 })
 *      聊天气泡里用 EfStreamText({ text: item.text, generating: item.generating, scrollable: false }),高度跟随内容,由外层列表滚动
 */
@ComponentV2
export struct EfStreamText {
  /**
   * 回答内容
   */
  @Param text: string = '';
  /**
   * 思考内容,有内容时显示在回答上方(灰色小字)
   */
  @Param reasoning: string = '';
  /**
   * 是否生成中,生成中在末尾显示闪烁光标
   */
  @Param generating: boolean = false;
  /**
   * 回答字体大小
   */
  @Param fontSize: number = 16;
  /**
   * 回答字体颜色
   */
  @Param fontColor: ResourceColor = '#182431';
  /**
   * 思考内容字体颜色
   */
  @Param reasoningColor: ResourceColor = '#99182431';
  /**
   * 光标字符
   */
  @Param cursor: string = '▍';
  /**
   * 光标颜色
   */
  @Param cursorColor: ResourceColor = '#0A59F7';
  /**
   * 内容为空且生成中时的提示
   */
  @Param placeholder: string = '思考中...';
  /**
   * 是否自动滚到底部
   */
  @Param autoScroll: boolean = true;
  /**
   * 内边距
   */
  @Param contentPadding: Padding | Length = 12;
  /**
   * 是否自带滚动(默认true,填满父容器);聊天气泡等放在列表里时传 false,高度跟随内容,由外层列表滚动
   */
  @Param scrollable: boolean = true;
  /**
   * 光标当前是否可见(闪烁)
   */
  @Local private cursorVisible: boolean = true;
  /**
   * 是否跟随到底部(用户往上翻时为 false)
   */
  private stickBottom: boolean = true;
  /**
   * 滚动控制器
   */
  private scroller: Scroller = new Scroller();
  /**
   * 光标闪烁定时器
   */
  private timerId: number = -1;

  aboutToAppear(): void {
    //1.初始就是生成中时开始闪烁
    if (this.generating) {
      this.startBlink();
    }
  }

  aboutToDisappear(): void {
    //1.页面销毁时停止定时器
    this.stopBlink();
  }

  /**
   * 生成状态变化时开始/停止光标闪烁
   */
  @Monitor('generating')
  onGeneratingChange(): void {
    if (this.generating) {
      this.stickBottom = true;
      this.startBlink();
    } else {
      this.stopBlink();
    }
  }

  /**
   * 内容变化时滚到底部
   */
  @Monitor('text', 'reasoning')
  onTextChange(): void {
    //1.未开启或用户正在往上看时不滚动
    if (!this.scrollable || !this.autoScroll || !this.stickBottom) {
      return;
    }
    //2.等布局更新后再滚动
    setTimeout(() => {
      this.scroller.scrollEdge(Edge.Bottom);
    }, 0);
  }

  /**
   * 开始光标闪烁
   */
  private startBlink(): void {
    this.stopBlink();
    this.cursorVisible = true;
    this.timerId = setInterval(() => {
      this.cursorVisible = !this.cursorVisible;
    }, 500);
  }

  /**
   * 停止光标闪烁
   */
  private stopBlink(): void {
    if (this.timerId >= 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
  }

  /**
   * 内容:思考内容 + 回答 + 光标
   */
  @Builder
  content() {
    Column({ space: 8 }) {
      //思考内容
      if (this.reasoning) {
        Text(this.reasoning)
          .fontSize(this.fontSize - 2)
          .fontColor(this.reasoningColor)
          .lineHeight((this.fontSize - 2) * 1.5)
          .width('100%')
          .padding({ left: 8 })
          .border({ width: { left: 2 }, color: { left: '#33182431' } })
      }
      //回答内容 + 光标
      Text() {
        if (!this.text && this.generating && !this.reasoning) {
          Span(this.placeholder).fontColor(this.reasoningColor)
        }
        Span(this.text)
        if (this.generating) {
          Span(this.cursor).fontColor(this.cursorVisible ? this.cursorColor : Color.Transparent)
        }
      }
      .fontSize(this.fontSize)
      .fontColor(this.fontColor)
      .lineHeight(this.fontSize * 1.6)
      .copyOption(CopyOptions.LocalDevice)
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(this.contentPadding)
  }

  build() {
    if (this.scrollable) {
      Scroll(this.scroller) {
        this.content()
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Auto)
      .edgeEffect(EdgeEffect.Spring)
      .onDidScroll(() => {
        //滚动到底部时恢复跟随,往上翻时停止跟随
        this.stickBottom = this.scroller.isAtEnd();
      })
    } else {
      this.content()
    }
  }
}
