/**
 * 开发自测页: 集中验证 ef_ui / ef_rcp 的弹窗、子窗口与请求能力,用于 API 升级和回归测试。
 * 启动方式: hdc shell aa start -a EntryAbility -b com.yunkss.csx.tool --ps page pages/DevVerify
 */
import {
  ToastUtil, DialogUtil, ImmersionUtil, WinDialogUtil, WinLoadingUtil, efRcp, efRcpClientApi, EfContext, LoadingUtil, ExceptionUtil,
  Cascade
} from '@yunkss/eftool';
import { AppConfig } from '../common/AppConfig';
import { RcpRegression } from '../common/RcpRegression';
import { CryptoRegression } from '../common/CryptoRegression';
import { JsonRegression } from '../common/JsonRegression';
import { AxiosRegression } from '../common/AxiosRegression';
import { P3Regression } from '../common/P3Regression';
import { SecureRegression } from '../common/SecureRegression';
import { TlcpRegression } from '../common/TlcpRegression';

@Entry
@Component
struct DevVerify {
  @State result: string = '等待操作';
  @State showLoad: boolean = false;
  @State showEx: boolean = false;
  @State showCascade: boolean = false;
  @State city: string = '';
  private clickSeq: number = 0;

  aboutToAppear(): void {
    efRcp.setBaseURL(AppConfig.BASE_URL).enableLogInterceptor().create().builder();
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
    Scroll() {
      Column({ space: 12 }) {
        Text('eftool 3.0 自测').fontSize(22).fontWeight(FontWeight.Bold)
        Text(this.result).fontSize(14).id('result')
        Button('Toast样式').onClick(() => {
          ToastUtil.showToast('自定义样式Toast', {
            backgroundColor: '#E6FF5722', textColor: Color.White, alignment: Alignment.Top, duration: 3000
          });
        })
        Button('Alert圆角').onClick(() => {
          DialogUtil.showAlertDialog({
            title: '圆角AlertDialog', msg: 'cornerRadius 8 + 背景色', cornerRadius: 8, backgroundColor: '#FFF3E0',
            alignment: DialogAlignment.Center
          });
        })
        Button('状态栏').onClick(async () => {
          try {
            await new ImmersionUtil().setStatusBar({ backgroundColor: '#FF5722', contentColor: '#FFFFFF' });
            this.result = '状态栏已设置';
          } catch (e) {
            this.result = '状态栏设置失败 ' + JSON.stringify(e);
          }
        })
        Button('组件Loading').onClick(() => {
          this.showLoad = true;
          setTimeout(() => {
            this.showLoad = false;
            this.result = '组件Loading已关闭';
          }, 1500);
        })
        Button('ExceptionUtil').onClick(() => {
          this.showEx = !this.showEx;
        })
        Button('Cascade').onClick(() => {
          this.showCascade = true;
        })
        Text(`city=${this.city}`).id('city')
        Button('EfContext状态').onClick(() => {
          this.result = `ready=${EfContext.isReady()} ui=${EfContext.getUIContext() !== undefined}`;
        })
        Button('Toast').onClick(() => {
          ToastUtil.showToast('Toast来自EfContext');
        })
        Button('Dialog').onClick(() => {
          DialogUtil.showDialog({ title: '标题', msg: 'showDialog 正常' });
        })
        Button('AlertDialog').onClick(() => {
          DialogUtil.showAlertDialog({ title: 'AlertDialog', msg: 'showAlertDialog 正常' });
        })
        Button('子窗口Loading').onClick(async () => {
          await WinLoadingUtil.showLoading({ content: '子窗口Loading...' });
          setTimeout(() => {
            WinLoadingUtil.closeLoading();
            this.result = '子窗口Loading已关闭';
          }, 1500);
        })
        Button('子窗口Alert').onClick(() => {
          WinDialogUtil.showAlert({
            title: '子窗口Alert',
            content: 'useSharedStorage 传参正常',
            okCallBack: () => {
              this.result = '子窗口Alert点击了确定';
            }
          });
        })
        Button('rcp请求+Loading').onClick(async () => {
          let res = await efRcpClientApi.get<Object>({
            baseURL: AppConfig.MOCK_URL, url: '/api/test/slow/1500', loadingTxt: 'rcp子窗口Loading', loading: true
          });
          this.result = JSON.stringify(res).slice(0, 200);
        })
        Button('P3回归').id('p3Regression').onClick(async () => {
          this.result = 'P3回归执行中...';
          try {
            this.result = await P3Regression.run(AppConfig.MOCK_URL);
          } catch (e) {
            let err = e as Error;
            this.result = `异常: ${err.message}\n${err.stack}`;
          }
        })
        Button('axios回归').id('axiosRegression').onClick(async () => {
          this.result = 'axios回归执行中...';
          try {
            this.result = await AxiosRegression.run(AppConfig.MOCK_URL);
          } catch (e) {
            let err = e as Error;
            this.result = `异常: ${err.message}\n${err.stack}`;
          }
        })
        Button('json回归').id('jsonRegression').onClick(() => {
          this.result = JsonRegression.run();
        })
        Button('crypto回归').id('cryptoRegression').onClick(async () => {
          this.result = 'crypto回归执行中...';
          try {
            this.result = await CryptoRegression.run(AppConfig.MOCK_URL);
          } catch (e) {
            let err = e as Error;
            this.result = `异常: ${err.message}\n${err.stack}`;
          }
        })
        Button('rcp回归').id('rcpRegression').onClick(async () => {
          this.result = 'rcp回归执行中...';
          try {
            this.result = await RcpRegression.run(AppConfig.MOCK_URL);
          } catch (e) {
            let err = e as Error;
            this.result = `异常: ${err.message}\n${err.stack}`;
          }
        })
        Button('secure回归').id('secureRegression').onClick(async () => {
          this.result = 'secure回归执行中...';
          try {
            this.result = await SecureRegression.run();
          } catch (e) {
            let err = e as Error;
            this.result = `异常: ${err.message}\n${err.stack}`;
          }
        })
        Button('tlcp回归').id('tlcpRegression').onClick(async () => {
          this.result = 'tlcp回归执行中...';
          try {
            this.result = await TlcpRegression.run();
          } catch (e) {
            let err = e as Error;
            this.result = `异常: ${err.message}\n${err.stack}`;
          }
        })
      }
      .width('100%')
      .padding(20)
    }
    .width('100%')
    .height('100%')

      LoadingUtil({ options: { show: this.showLoad, content: '组件Loading...' } })
      ExceptionUtil({
        options: {
          show: this.showEx,
          clickCallBack: (index: number) => {
            this.result = `ExceptionUtil回调 ${index} #${++this.clickSeq}`;
          }
        }
      })
      Cascade({ show: $showCascade, callCity: $city })
    }
  }
}
