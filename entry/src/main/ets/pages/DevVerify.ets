/**
 * 开发自测页: 集中验证 ef_ui / ef_rcp 的弹窗、子窗口与请求能力,用于 API 升级和回归测试。
 * 启动方式: hdc shell aa start -a EntryAbility -b com.yunkss.csx.tool --ps page pages/DevVerify
 */
import {
  ToastUtil, DialogUtil, WinDialogUtil, WinLoadingUtil, efRcp, efRcpClientApi, EfContext
} from '@yunkss/eftool';
import { AppConfig } from '../common/AppConfig';

@Entry
@Component
struct DevVerify {
  @State result: string = '等待操作';

  aboutToAppear(): void {
    efRcp.setBaseURL(AppConfig.BASE_URL).enableLogInterceptor().create().builder();
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        Text('eftool 3.0 自测').fontSize(22).fontWeight(FontWeight.Bold)
        Text(this.result).fontSize(14).id('result')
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
          let res = await efRcpClientApi.get<Object>({ url: '/api/eftool/get/3001', loadingTxt: 'rcp子窗口Loading' });
          this.result = JSON.stringify(res).slice(0, 200);
        })
      }
      .width('100%')
      .padding(20)
    }
  }
}
