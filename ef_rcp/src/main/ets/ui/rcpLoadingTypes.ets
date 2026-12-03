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

/**
 * Loading 相关的类型(3.0拆分)。与 UI 页面分开,避免在 @Concurrent/Worker 子线程中加载 ef_rcp 时引入 UI 运行时
 */
export interface RcpLoadingParam {
  content?: ResourceStr;
  fontSize?: string | number;
  position?: Alignment;
  imgLayout?: RcpImgLayout;
  layoutShape?: RcpLoadingShape;
  winBgColor?: string;
}

/**
 * 弹框形状布局
 */
export enum RcpLoadingShape {
  /**
   * 正方形
   */
  SQUARE,
  /**
   * 矩形
   */
  RECTANGLE
}

/**
 * 图片文字布局枚举
 */
export enum RcpImgLayout {
  /**
   * 图片在文字上方
   */
  TOP,
  /**
   * 图片在文字下方
   */
  BOTTOM,
  /**
   * 图片在文字左侧
   */
  LEFT,
  /**
   * 图片在文字右侧
   */
  RIGHT
}