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


import { UiConst } from '@yunkss/ef_core'
import { util } from '@kit.ArkTS'
import { BusinessError } from '@kit.BasicServicesKit';
import { ToastUtil } from '../prompt/ToastUtil';

/**
 * 下划线样式
 */
@Extend(Text)
function cascadeUnderLine(selected: boolean) {
  .height(UiConst.VP_3)
  .backgroundColor(selected ? "#1989fa" : "fff")
  .width(UiConst.VP_45)
  .margin({ top: UiConst.NUMBER_5 })
}

/**
 * 顶部省市区文字样式
 * @param selected
 */
@Extend(Text)
function txtColor(selected: boolean, fontSize: number | string) {
  .fontSize(fontSize)
  .fontColor(selected ? "#969799" : "#000")
  .fontWeight(selected ? FontWeight.Normal : FontWeight.Bold)
}

/**
 * 省市区list样式
 */
@Extend(Text)
function cityTxtColor() {
  .fontSize(UiConst.FONT_16)
  .textAlign(TextAlign.Start)
  .padding({ top: UiConst.NUMBER_3, bottom: UiConst.NUMBER_3 })
  // .backgroundColor("#f7f8fa")
}

/**
 * @Author csx
 * @DateTime 2024/3/26 10:02:02
 * @TODO Cascade  级联选择器
 * @Use 详细使用方法以及文档详见ohpm官网,地址https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_ui
 */
@Component
export struct Cascade {
  //反会给上一级的数据
  @Link callCity: string
  //是否显示
  @Link show: boolean
  //显示城市
  @State private showCity: boolean = false
  //显示区域
  @State private showArea: boolean = false
  private provinceList: Array<City> = new Array();
  //点击选择的数据
  @State private selectData: cascadeCity = new cascadeCity();
  //当前list显示的数据
  @State private currentList: Array<City> = new Array();
  //当前省市区选择的下标
  @State private selectIndex: number = 0;
  //顶部已选择省市区字体大小
  @State titleFontSize: number | string = UiConst.FONT_16;

  aboutToAppear() {
    if (this.provinceList.length == 0) {
      this.init();
    }
  }

  /**
   * 初始化城市数据
   */
  private init() {
    try {
      //获取区域数据
      let jsonStr = this.getUIContext().getHostContext()!.resourceManager.getRawFileContentSync("area.json");
      //转码
      let textCoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
      let vStr = textCoder.decodeToString(jsonStr, { stream: false });
      //获取数据
      this.provinceList = JSON.parse(vStr) as Array<City>;
      this.provinceList.forEach(province => {
        //默认将省数据赋值给当前listview对应的数据
        this.currentList.push(new City(province.name, province.code));
      })
    } catch (error) {
      let code = (error as BusinessError).code;
      let message = (error as BusinessError).message;
      ToastUtil.showToast(`获取区域数据出错, 错误编码: ${code}, 原因: ${message}.`);
    }
  }

  /**
   * 获取城市数据
   * @param prevCode 省code
   * @returns
   */
  private getCityData(prevCode: string): Array<City> {
    const province = this.provinceList.find((pro: City) => pro.code == prevCode);
    return province?.children ?? new Array<City>();
  }

  /**
   * 获取区县数据
   * @param prevCode 省code
   * @param cityCode 市code
   * @returns
   */
  private getAreaData(prevCode: string, cityCode: string): Array<City> {
    const city = this.getCityData(prevCode).find((item: City) => item.code == cityCode);
    return city?.children ?? new Array<City>();
  }

  /**
   * 完成选择并回传(3.0: 只有两级或一级的地区,如台湾、香港、澳门,在没有下一级时直接完成)
   */
  private finish(): void {
    this.callCity = [this.selectData.provinceName, this.selectData.cityName, this.selectData.areaName]
      .filter((name: string) => name !== '')
      .join('/');
    this.reset();
  }

  /**
   * 重置数据
   */
  private reset() {
    this.show = !this.show;
    this.showCity = false;
    this.showArea = false;
    this.selectData = new cascadeCity();
    this.currentList = new Array();
    this.selectIndex = 0;
    this.currentList = this.getProvinceData();
  }

  /**
   * 获取省数据
   * @returns
   */
  private getProvinceData(): Array<City> {
    let provList: Array<City> = new Array();
    this.provinceList.forEach(province => {
      //默认将省数据赋值给当前listview对应的数据
      provList.push(new City(province.name, province.code));
    })
    return provList;
  }

  @Builder
  cascadeContent() {
      //顶部
      Column() {
        Row() {
          Text('请选择地区').fontWeight('bold').fontSize(UiConst.FONT_16)
          Image(this.getUIContext().getHostContext()!.resourceManager.getMediaBase64ByNameSync("close"))
            .width(UiConst.VP_15)
            .height(UiConst.VP_15)
            .onClick(() => {
              this.reset()
            })
        }
        .width('100%')
        .padding({
          top: UiConst.NUMBER_15,
          left: UiConst.NUMBER_20,
          right: UiConst.NUMBER_25,
          bottom: UiConst.NUMBER_10
        })
        .alignItems(VerticalAlign.Center)
        .justifyContent(FlexAlign.SpaceBetween)
      }

      //中部选择区域
      Row() {
        //省市区
        Column() {
          if (this.selectIndex == 0 && !this.selectData.provinceName) {
            Text("请选择").txtColor(true, this.titleFontSize)
            Text(" ").cascadeUnderLine(true)
          } else {
            Text(this.selectData.provinceName).txtColor(false, this.titleFontSize).onClick(() => {
              this.selectIndex = 0;
              this.currentList = this.getProvinceData();
            })
            Text(" ").cascadeUnderLine(this.selectIndex == 0)
          }
        }.margin({ right: UiConst.NUMBER_20 })

        //市
        if (this.showCity) {
          Column() {
            if (this.selectIndex === 1 && !this.selectData.cityName) {
              Text("请选择").txtColor(true, this.titleFontSize)
              Text(" ").cascadeUnderLine(true)
            } else {
              Text(this.selectData.cityName).txtColor(false, this.titleFontSize).onClick(() => {
                this.selectIndex = 1;
                this.currentList = this.getCityData(this.selectData.provinceCode);
              })
              Text(" ").cascadeUnderLine(this.selectIndex == 1)
            }
          }.margin({ right: UiConst.NUMBER_20 })
        }
        //区
        if (this.showArea) {
          //区域
          Column() {
            if (this.selectIndex === 2 && !this.selectData.areaName) {
              Text("请选择").txtColor(true, this.titleFontSize)
              Text(" ").cascadeUnderLine(true)
            } else {
              Text(this.selectData.areaName).txtColor(false, this.titleFontSize).onClick(() => {
                this.selectIndex = 2;
                this.currentList = this.getAreaData(this.selectData.provinceCode, this.selectData.cityCode);
              })
              Text(" ").cascadeUnderLine(this.selectIndex == 2)
            }
          }
        }
      }
      .width("100%")
      .margin({ top: UiConst.NUMBER_10, left: UiConst.VP_35 })
      .justifyContent(FlexAlign.Start)
      .alignItems(VerticalAlign.Center)

      Row() {
        List({ space: UiConst.NUMBER_5, initialIndex: 0 }) {
          ForEach(this.currentList, (item: City) => {
            ListItem() {
              Row() {
                if (this.selectIndex === 0) {
                  Text(item.name)
                    .cityTxtColor()
                    .fontColor(item.code == this.selectData.provinceCode ? "#1989fa" : "#323233")
                  if (item.code == this.selectData.provinceCode) {
                    Image(this.getUIContext().getHostContext()!.resourceManager.getMediaBase64ByNameSync("ok")).width(UiConst.VP_15).height(UiConst.VP_15)
                  }
                }
                if (this.selectIndex === 1) {
                  Text(item.name)
                    .cityTxtColor()
                    .fontColor(item.code == this.selectData.cityCode ? "#1989fa" : "#323233")
                  if (item.code == this.selectData.cityCode) {
                    Image(this.getUIContext().getHostContext()!.resourceManager.getMediaBase64ByNameSync("ok")).width(UiConst.VP_15).height(UiConst.VP_15)
                  }
                }
                if (this.selectIndex === 2) {
                  Text(item.name)
                    .cityTxtColor()
                    .fontColor(item.code == this.selectData.areaCode ? "#1989fa" : "#323233")
                  if (item.code == this.selectData.areaCode) {
                    Image(this.getUIContext().getHostContext()!.resourceManager.getMediaBase64ByNameSync("ok")).width(UiConst.VP_15).height(UiConst.VP_15)
                  }
                }
              }
              .width("100%")
              .justifyContent(FlexAlign.SpaceBetween)
              .alignItems(VerticalAlign.Center)
              .padding({ right: UiConst.NUMBER_20 })
            }
            .margin({ top: UiConst.NUMBER_5, bottom: UiConst.NUMBER_5 })
            .onClick(() => {
              //点击赋值选中的数据
              if (this.selectIndex === 0) {
                this.selectData.provinceName = item.name;
                this.selectData.provinceCode = item.code;
                this.selectData.cityCode = "";
                this.selectData.cityName = "";
                this.selectData.areaCode = "";
                this.selectData.areaName = "";
                const cities = this.getCityData(item.code);
                if (cities.length === 0) {
                  this.finish();
                  return;
                }
                this.showCity = true;
                setTimeout(() => {
                  this.currentList = cities;
                  this.selectIndex = 1;
                }, 200)
              }
              if (this.selectIndex === 1) {
                this.selectData.cityName = item.name;
                this.selectData.cityCode = item.code;
                this.selectData.areaCode = "";
                this.selectData.areaName = "";
                const areas = this.getAreaData(this.selectData.provinceCode, item.code);
                if (areas.length === 0) {
                  this.finish();
                  return;
                }
                this.showArea = true;
                setTimeout(() => {
                  this.currentList = areas;
                  this.selectIndex = 2;
                }, 200)
              }
              if (this.selectIndex === 2) {
                this.selectData.areaName = item.name;
                this.selectData.areaCode = item.code;
                //赋值后初始化数据
                this.finish();
              }
            })
          }, (item: City) => item.code)
        }
        .listDirection(Axis.Vertical) // 排列方向
        .edgeEffect(EdgeEffect.None)
        .width('100%')
        .scrollBar(BarState.Auto)
        .scrollBarWidth(UiConst.NUMBER_3)
        .scrollBarColor(UiConst.PRIMARY_COLOR)
        .padding({ bottom: UiConst.NUMBER_10 })
      }
      .height('100%')
      .width("100%")
      .alignItems(VerticalAlign.Top)
      .padding({ left: UiConst.NUMBER_20 })
  }

  build() {
    Column()
      .width(0)
      .height(0)
      .bindSheet($$this.show, this.cascadeContent(), {
        height: 600,
        dragBar: false,
        showClose: false
      })
  }
}

/**
 * 回调的选中数据
 */
class cascadeCity {
  provinceName: string = '';
  provinceCode: string = '';
  cityName: string = '';
  cityCode: string = '';
  areaName: string = '';
  areaCode: string = '';
}

/**
 * 选择器所需的数据
 */
class City {
  name: string;
  code: string;
  children: Array<City> = new Array<City>();

  constructor(name: string, code: string) {
    this.name = name;
    this.code = code;
  }
}