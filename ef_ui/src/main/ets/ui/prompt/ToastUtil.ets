/**
 Copyright 2024 csx - @yunkss/ef_ui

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

import { UiConst as Const, EfContext } from '@yunkss/ef_core'
import { promptAction } from '@kit.ArkUI';

/**
 * @Author csx
 * @DateTime 2024/1/24 19:31
 * @TODO ToastUtil 文本提示框工具类
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_ui
 */
export class ToastUtil {
  /**
   * 弹出文本消息提示框,默认时长为2s,距离底部默认为20vp
   * @param msg 提示消息
   * @param options: {duration:'',bottom:'',showMode:0}  提示参数duration为显示时长，bottom为距离底部位置,showMode设置弹窗是否显示在应用之上0内,1上
   */
  static showToast(msg: ResourceStr, options?: toastOptions): void {
    if (!options) {
      options = new toastOptions();
    }
    let toast: promptAction.ShowToastOptions = {
      message: msg,
      duration: options.duration ?? Const.ANIMATION_DURATION,
      bottom: options.bottom ?? '20vp',
      showMode: options.showMode ?? 0,
      //3.0: 用 ?? 判断,alignment 传 0(TopStart)也能生效
      alignment: options.alignment ?? Alignment.Center
    };
    //3.0新增样式(ID223X)
    if (options.offset) {
      toast.offset = options.offset;
    }
    if (options.backgroundColor !== undefined) {
      toast.backgroundColor = options.backgroundColor;
      //设置背景色时关闭默认模糊,否则颜色会和模糊叠加
      toast.backgroundBlurStyle = options.backgroundBlurStyle ?? BlurStyle.NONE;
    } else if (options.backgroundBlurStyle !== undefined) {
      toast.backgroundBlurStyle = options.backgroundBlurStyle;
    }
    if (options.textColor !== undefined) {
      toast.textColor = options.textColor;
    }
    if (options.shadow !== undefined) {
      toast.shadow = options.shadow;
    }
    EfContext.getUIContext().getPromptAction().showToast(toast)
  }
}

/**
 * toast弹窗入参对象
 */
class toastOptions {
  duration?: number;
  bottom?: string | number;
  showMode?: number;
  alignment?: number;
  /**
   * 相对 alignment 的偏移(3.0新增)
   */
  offset?: Offset;
  /**
   * 背景色(3.0新增)
   */
  backgroundColor?: ResourceColor;
  /**
   * 文字颜色(3.0新增)
   */
  textColor?: ResourceColor;
  /**
   * 背景模糊材质(3.0新增)
   */
  backgroundBlurStyle?: BlurStyle;
  /**
   * 阴影(3.0新增)
   */
  shadow?: ShadowOptions | ShadowStyle;
}