/**
 Copyright 2024 csx - @yunkss/ef_core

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

import { hilog } from '@kit.PerformanceAnalysisKit';
import { common } from '@kit.AbilityKit';

/**
 * @Author csx
 * @DateTime 2023/12/29 20:10
 * @TODO Logger   日志工具类
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_core
 */
export class Logger {
  /**
   * 单条日志的最大字符数。hilog 单条上限约 4096 字节,中文按3字节算,这里取1000字符保证不被截断
   */
  private static maxSize: number = 1000;
  private static domain: number = 0xFF00;
  private static prefix: string = 'efTool';
  private static seq: number = 0;

  /**
   * 初始化日志
   * @param prefix 日志tag,默认 efTool
   * @param ctx 上下文(3.0起可不传,保留参数兼容2.x)
   * @param domain 日志domain,默认 0xFF00
   */
  static init(prefix: string = 'efTool', ctx?: common.Context, domain: number = 0xFF00) {
    Logger.prefix = prefix;
    Logger.domain = domain;
  }

  /**
   * 设置单条日志最大字符数(3.0新增),超过后自动分段打印
   */
  static setMaxSize(size: number): void {
    if (size > 0) {
      Logger.maxSize = size;
    }
  }

  static debug(...args: string[]): void {
    Logger.print(hilog.LogLevel.DEBUG, args);
  }

  static info(...args: string[]): void {
    Logger.print(hilog.LogLevel.INFO, args);
  }

  static warn(...args: string[]): void {
    Logger.print(hilog.LogLevel.WARN, args);
  }

  static error(...args: string[]): void {
    Logger.print(hilog.LogLevel.ERROR, args);
  }

  static fatal(...args: string[]): void {
    Logger.print(hilog.LogLevel.FATAL, args);
  }

  /**
   * 兼容2.x: 自定义输出,超长时分段回调
   */
  static printLog(logCallBack: (prefix: string, args: string[] | string) => void, ...args: string[]) {
    const parts = Logger.split(args.join(''));
    if (parts.length === 1) {
      logCallBack(Logger.prefix, parts[0]);
      return;
    }
    const id = Logger.nextId();
    parts.forEach((part: string, index: number) => {
      logCallBack(Logger.prefix, `[${id} ${index + 1}/${parts.length}] ${part}`);
    });
  }

  /**
   * 3.0: 所有级别都支持超长分段(IAREKS),分段时带上同一个编号和序号,方便在日志里拼回去
   */
  private static print(level: hilog.LogLevel, args: string[]): void {
    const parts = Logger.split(args.join(''));
    if (parts.length === 1) {
      Logger.write(level, parts[0]);
      return;
    }
    const id = Logger.nextId();
    parts.forEach((part: string, index: number) => {
      Logger.write(level, `[${id} ${index + 1}/${parts.length}] ${part}`);
    });
  }

  private static write(level: hilog.LogLevel, content: string): void {
    switch (level) {
      case hilog.LogLevel.DEBUG:
        hilog.debug(Logger.domain, Logger.prefix, '%{public}s', content);
        break;
      case hilog.LogLevel.INFO:
        hilog.info(Logger.domain, Logger.prefix, '%{public}s', content);
        break;
      case hilog.LogLevel.WARN:
        hilog.warn(Logger.domain, Logger.prefix, '%{public}s', content);
        break;
      case hilog.LogLevel.ERROR:
        hilog.error(Logger.domain, Logger.prefix, '%{public}s', content);
        break;
      default:
        hilog.fatal(Logger.domain, Logger.prefix, '%{public}s', content);
        break;
    }
  }

  private static split(content: string): string[] {
    if (content.length <= Logger.maxSize) {
      return [content];
    }
    const parts: string[] = [];
    for (let i = 0; i < content.length; i += Logger.maxSize) {
      parts.push(content.substring(i, i + Logger.maxSize));
    }
    return parts;
  }

  private static nextId(): string {
    Logger.seq = (Logger.seq + 1) % 100000;
    return 'L' + Logger.seq;
  }
}
