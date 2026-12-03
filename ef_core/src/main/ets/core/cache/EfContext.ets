/**
 Copyright 2026 csx - @yunkss/ef_core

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
import { common } from '@kit.AbilityKit';
import { UIContext, window } from '@kit.ArkUI';

/**
 * @Author csx
 * @DateTime 2026/12/03
 * @TODO EfContext  eftool统一上下文入口
 * 全局函数getContext()自API 18起废弃,eftool 3.0起所有工具类统一从此处获取Context与UIContext。
 * 使用前需在UIAbility中初始化一次:
 * ```
 * onWindowStageCreate(windowStage: window.WindowStage): void {
 *   EfContext.init(this.context);
 *   windowStage.loadContent('pages/Index', () => {
 *     EfContext.initByWindowStage(windowStage);
 *   });
 * }
 * ```
 */
export class EfContext {
  private static context?: common.Context;
  private static uiContext?: UIContext;

  /**
   * 初始化应用上下文(建议在UIAbility的onCreate或onWindowStageCreate中调用)
   * @param context UIAbilityContext或其他Context
   * @param uiContext 可选,主窗口的UIContext
   */
  static init(context: common.Context, uiContext?: UIContext): void {
    EfContext.context = context;
    if (uiContext) {
      EfContext.uiContext = uiContext;
    }
  }

  /**
   * 通过WindowStage初始化UIContext,需在windowStage.loadContent的回调中调用
   * @param windowStage 主窗口WindowStage
   */
  static initByWindowStage(windowStage: window.WindowStage): void {
    let uiContext = windowStage.getMainWindowSync().getUIContext();
    EfContext.setUIContext(uiContext);
  }

  /**
   * 设置UIContext(多窗口场景可在窗口切换时更新)
   * @param uiContext UIContext
   */
  static setUIContext(uiContext: UIContext): void {
    EfContext.uiContext = uiContext;
    if (!EfContext.context) {
      EfContext.context = uiContext.getHostContext();
    }
  }

  /**
   * 是否已完成初始化(Context可用)
   */
  static isReady(): boolean {
    return EfContext.context !== undefined || EfContext.uiContext !== undefined;
  }

  /**
   * 获取Context
   */
  static getContext(): common.Context {
    let ctx = EfContext.context ?? EfContext.uiContext?.getHostContext();
    if (!ctx) {
      throw new Error('[eftool] EfContext未初始化,请先在UIAbility中调用EfContext.init(this.context)');
    }
    return ctx;
  }

  /**
   * 获取UIAbilityContext
   */
  static getAbilityContext(): common.UIAbilityContext {
    return EfContext.getContext() as common.UIAbilityContext;
  }

  /**
   * 获取UIContext
   */
  static getUIContext(): UIContext {
    if (!EfContext.uiContext) {
      throw new Error('[eftool] UIContext未初始化,请在windowStage.loadContent回调中调用EfContext.initByWindowStage(windowStage)');
    }
    return EfContext.uiContext;
  }
}
