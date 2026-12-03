/**
 Copyright 2024 csx - @yunkss/ef_rcp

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

import { display, window } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { Logger, RandomUtil, EfContext } from '@yunkss/ef_core';
import { RcpLoadingParam, RcpImgLayout, RcpLoadingShape } from './rcpLoadingTypes';



/**
 * @Author csx
 * @DateTime 2024/6/19 00:16
 * @TODO RcpLoadingUtil  子窗口方式实现全局加载框
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_rcp
 */
export class RcpLoadingUtil {
  /**
   * 正在创建/已创建的窗口,closeLoading 时会等待创建完成后再销毁,避免关闭早于创建导致窗口残留
   */
  private static creating?: Promise<window.Window | undefined>;
  /**
   * 当前未关闭的 loading 次数,多个并发请求共用一个窗口
   */
  private static showTimes: number = 0;

  /**
   * 显示加载框
   * @param options 加载框配置
   */
  static async showLoading(options?: RcpLoadingParam): Promise<void> {
    //创建后计数器加一  思路由coder_liu提供
    RcpLoadingUtil.showTimes += 1;
    if (RcpLoadingUtil.showTimes > 1) {
      //已经有一个在显示了，不要过多的创建
      return;
    }
    RcpLoadingUtil.creating = RcpLoadingUtil.createLoadingWindow(options);
    await RcpLoadingUtil.creating;
  }

  private static async createLoadingWindow(options?: RcpLoadingParam): Promise<window.Window | undefined> {
    let windowClass: window.Window | undefined = undefined;
    try {
      let ctx = EfContext.getAbilityContext();
      //当前窗口的编码
      let winName = 'rcpLoading' + RandomUtil.randomNumber(2000, 2000000);
      //创建存储
      let efStorage = new LocalStorage();
      //创建窗口
      windowClass = await window.createWindow({
        name: winName,
        windowType: window.WindowType.TYPE_DIALOG,
        ctx: ctx
      });
      //更新属性
      if (options) {
        if (options.imgLayout == undefined) {
          options.imgLayout = RcpImgLayout.RIGHT;
        }
        if (options.layoutShape == undefined) {
          options.layoutShape = RcpLoadingShape.RECTANGLE;
        }
        //存储数据
        efStorage.setOrCreate('rcpLoadingOptions', options);
      }
      //用到时才加载命名路由页面(3.0),子线程中不会加载 UI 模块
      await import('./rcpLoading');
      await windowClass.loadContentByName('rcpLoading', efStorage);
      //获取屏幕四大角
      let d = display.getDefaultDisplaySync();
      //设置窗口大小
      await windowClass.resize(d.width, d.height);
      // 设置窗口背景颜色
      windowClass.setWindowBackgroundColor('#00000000');
      //显示窗口
      await windowClass.showWindow();
      return windowClass;
    } catch (exception) {
      Logger.warn('创建窗口失败,原因为:', JSON.stringify(exception));
      if (windowClass) {
        try {
          await windowClass.destroyWindow();
        } catch (e) {
          Logger.warn('销毁窗口失败,原因为:', JSON.stringify(e));
        }
      }
      return undefined;
    }
  }

  /**
   * 关闭加载框,所有并发请求都结束后才真正销毁窗口
   */
  static async closeLoading(): Promise<void> {
    if (RcpLoadingUtil.showTimes <= 0) {
      RcpLoadingUtil.showTimes = 0;
      return;
    }
    RcpLoadingUtil.showTimes -= 1;
    if (RcpLoadingUtil.showTimes > 0) {
      return;
    }
    const creating = RcpLoadingUtil.creating;
    RcpLoadingUtil.creating = undefined;
    if (!creating) {
      return;
    }
    const win = await creating;
    if (win) {
      try {
        await win.destroyWindow();
      } catch (e) {
        Logger.warn('销毁窗口失败,原因为:', JSON.stringify(e));
      }
    }
  }
}
