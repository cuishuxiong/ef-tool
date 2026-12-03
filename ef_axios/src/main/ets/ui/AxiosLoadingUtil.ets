/**
 Copyright 2024 csx - @yunkss/ef_axios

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
import { efAxiosLoadingOptions, ImgLayout, LoadingShape } from './axiosLoading';

import('./axiosLoading'); // 引入命名路由页面


/**
 * @Author csx
 * @DateTime 2024/6/19 00:16
 * @TODO WinLoadingUtil  子窗口方式实现全局加载框
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_axios
 */
export class WinLoadingUtil {
  /**
   * 正在创建/已创建的窗口,closeLoading 会等待创建完成后再销毁,避免关闭早于创建导致窗口残留、计数变负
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
  static async showLoading(options?: efAxiosLoadingOptions): Promise<void> {
    //创建后计数器加一  思路由coder_liu提供
    WinLoadingUtil.showTimes += 1;
    if (WinLoadingUtil.showTimes > 1) {
      //已经有一个在显示了，不要过多的创建
      return;
    }
    WinLoadingUtil.creating = WinLoadingUtil.createLoadingWindow(options);
    await WinLoadingUtil.creating;
  }

  private static async createLoadingWindow(options?: efAxiosLoadingOptions): Promise<window.Window | undefined> {
    let windowClass: window.Window | undefined = undefined;
    try {
      let ctx = EfContext.getAbilityContext();
      //当前窗口的编码
      let winName = 'efAxiosLoading' + RandomUtil.randomNumber(2000, 2000000);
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
        if (!options.content) {
          options.content = '小的正在努力加载中...';
        }
        if (options.imgLayout == undefined) {
          options.imgLayout = ImgLayout.RIGHT;
        }
        if (options.layoutShape == undefined) {
          options.layoutShape = LoadingShape.RECTANGLE;
        }
        //存储数据
        efStorage.setOrCreate('efAxiosLoadingOptions', options);
      }
      await windowClass.loadContentByName('efAxiosLoading', efStorage);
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
   * 关闭加载框,所有并发请求都结束后才真正销毁窗口;计数不会小于0
   */
  static async closeLoading(): Promise<void> {
    if (WinLoadingUtil.showTimes <= 0) {
      WinLoadingUtil.showTimes = 0;
      return;
    }
    WinLoadingUtil.showTimes -= 1;
    if (WinLoadingUtil.showTimes > 0) {
      return;
    }
    const creating = WinLoadingUtil.creating;
    WinLoadingUtil.creating = undefined;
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
