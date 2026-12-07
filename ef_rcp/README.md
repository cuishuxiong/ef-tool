# <center>ef_rcp</center>

# <center>V2.1.1(API18)</center>

--------------------------------------------------------------------------------

## 📚简介

`ef_rcp`是`eftool`的rcp网络请求相关包.提供了rcp的上传,下载,post,get,cancel,delete,put等操作,2.1.0起支持SSE流式请求(大模型打字机效果、服务端推送)

> 你可以引入使用，也可以**拷贝**和修改使用，如需分享扩展
> ### **希望可以注明原出处即可**
> 也希望能把bug及时反馈回来。

> 我努力健全**中文**注释，为源码学习者提供良好地学习环境，争取做到人人都能看得懂。

## 🛠️包含组件

| 模块             | 介绍                                   |
|----------------|--------------------------------------|
| efRcp          | 提供针对efRcp的一系列请求相关功能的配置工具类            |
| EfRcp          | efRcp的类,可通过EfRcp.newInstance()创建独立实例(2.0.0+) |
| efRcpConfig    | efRcp所有的相关配置命名空间                     |
| efRcpClientApi | 提供针对于统一post,get,delete,put等请求的灵活封装   |
| EfRcpClientApi | efRcpClientApi的类,可绑定指定EfRcp实例(2.0.0+)    |
| EfRcpError     | efRcp的统一异常处理对象,内置toString方法          |
| EfRcpResponse  | efRcp的统一响应对象,成功请求的数据为data异常的结果为error |
| EfSseMessage   | SSE的一条消息,含event/data/id/retry,msg.json()直接解析(2.1.0+) |
| EfSseParser    | 按SSE规范解析文本流的解析器,一般无需直接使用(2.1.0+) |

## 📦安装

### 🍊ohpm

* 执行安装命令

```
ohpm install @yunkss/ef_rcp
```

* 特殊说明

> ef_rcp依赖于ef_json,故将依赖引入为dependencies方式,即开发者在使用ef_rcp时无需自行引入ef_json,ef_rcp会自动下载对应依赖版本
> 但如果开发者自身业务需要使用JSON相关内容，则仍需要自行引入ef_json
> 2.0.0起最低兼容API18,API12~17请继续使用1.x版本;使用前需在UIAbility中初始化EfContext(见ef_core)

## 📦使用

### 1.在项目中引入插件

```
import { efRcpClientApi, efRcpConfig,xxxx} from '@yunkss/ef_rcp'
```

类按需引入,项目需要使用那个就引入

### 2.ef_rcp使用API

##### 前言

> efRcp封装需要大家共建和提出建议与需求,已完善传post,postForm,put,get,delete,cancel请求,统一上传下载,以及配置证书,期待大家提出宝贵意见

> 后端Demo示例为Java开发,大家自行下载使用与阅读,如有问题请提出Issue

> 后端Demo示例地址[点此访问](https://gitee.com/yunkss/ef-axios-java)

##### 1.efRcpConfig配置类参数详解(2.0.0有改动)

* timeout 超时对象

```
    /**
     * 允许建立连接的最长时间
     */
    connectMs?: number;
    /**
     * 允许传输数据的最长时间
     */
    transferMs?: number;
```

* sysCodeEvent 系统级别的请求响应码对象(1.0.1有改动)

```
    /**
     * 请求响应码监听-业务自行处理数据
     */
    listener: (code: number) => void = () => {};
```

* businessCodeEvent 业务级别的请求响应码对象(1.0.1+)

```
    /**
     * 业务级别自定义错误编码/异常code字段名称
     */
    businessCodeName: string = '';
    /**
     * 请求响应码监听-业务自行处理数据
     */
    listener: (code: Object | null) => void = () => {
    };
```

* codeEvent 系统级别和业务自定义级别请求响应码对象(1.0.8+)

```
  /**
   * 业务级别自定义错误编码/异常code字段名称
   */
  businessCodeName: string = '';
  /**
   * 请求响应码监听-业务自行处理数据sysCode系统级别编码,busCode业务自定义编码
   */
  listener: (sysCode: Object | null, busCode: Object | null) => void = () => {
  };
```

* cryptoEvent 请求拦截加解密操作

```
    /**
     * 请求加密操作-业务自行处理数据 - 默认无任何操作直接返回
     */
    requestEncoder: (request: rcp.RequestContext) => rcp.RequestContext =
      (request: rcp.RequestContext): rcp.RequestContext => {
        return request;
      };
    /**
     * 请求解密操作-业务自行处理数据 - 默认无任何操作直接返回
     */
    responseDecoder: (response: rcp.Response) => rcp.Response =
      (response: rcp.Response): rcp.Response => {
        return response;
      };
```

* sessionListener 会话监听器

```
    /**
     * 会话关闭事件回调。会话关闭时调用
     */
    onClosed: () => void = () => {};
    /**
     * 会话取消事件的回调。会话取消时调用
     */
    onCanceled: () => void = () => {};
```

* uploadEvent 上传相关事件

```
    /**
     * 监听上传进度
     */
    onUploadProgress: (progress: number) => void = (progress: number) => {};
```

> 2.0.0起单个请求可通过uploadParams.onProgress单独设置进度回调,优先于全局

* downloadEvent 下载相关事件

```
    /**
     * 监听下载进度
     */
    onDownloadProgress: (progress: number) => void = (progress: number) => {};
```

> 2.0.0起单个请求可通过downloadParams.onProgress单独设置进度回调,优先于全局

* securityCfg 证书相关配置

```
    /**
     * 证书颁发机构
     */
    remoteValidation?: 'system' | 'skip' | rcp.CertificateAuthority | rcp.ValidationCallback = 'system';
    /**
     * 客户端证书,身份认证
     */
    certificate?: rcp.ClientCertificate;
    /**
     * 安全连接期间的服务器身份验证配置
     */
    serverAuthentication?: rcp.ServerAuthentication
```

* securityUtil 证书工具类

```
    /**
     * 读取证书内容
     * @param certPath 证书地址需要为沙箱环境地址
     * @returns 证书字符串
     */
    static readClientCerts(certPath: string): string;
```

* loading 全局加载对象设置(2.0.0有改动)

```
    /**
     * 是否启用 - 默认true
     */
    static enable: boolean = true;
    /**
     * loading提示内容 - 默认为【努力获取数据中,请稍后...】 2.0.0起支持ResourceStr
     */
    static content: ResourceStr = '努力获取数据中,请稍后...';
    /**
     * 动画builder属性-图片类-只支持gif动图 暂不支持在内部使用状态变量
     */
    static imgBuilder?: WrappedBuilder<[]>;
    /**
     * loading是否为lottie动画
     */
    static enableLottie: boolean = false
    /**
     * lottie动画所需画板 - enableLottie 为true时生效 2.0.0起改为用到时才创建
     */
    static get lottieRenderingCtx(): CanvasRenderingContext2D;
    /**
     * 自定义Loading弹框 1.0.8+
     */
    static loadingBuilder?: WrappedBuilder<[]>;
```

* token token相关配置

```
    /**
     * 登录成功后的token的key
     */
    static tokenName: string = 'authorization';
    /**
     * 登录成功后的token值
     */
    static tokenValue: string = '';
```

* commonParams 请求公共传参(2.0.0有改动)

```
    /**
    * 基础请求前缀地址 非必填 需要时设置
    */
    baseURL?:string; 
    /**
     * 请求路径 必填
     */
    url: string = '';
    /**
     * 当次请求需要设置的请求头
     */
    headers?: Record<string, string>;
    /**
     * 当次请求需要设置的cookies
     */
    cookies?: Record<string, string>;
    /**
     * 当次请求需要设置的loading文本 2.0.0起支持ResourceStr
     */
    loadingTxt?: ResourceStr;
    /**
     * 当次请求的临时开启或关闭Loading控制(1.0.6+)
     */
    loading?: boolean;
    /**
     * Loading窗口的背景颜色(1.0.7+)
     */
    loadingColor?: string;
    /**
     * 本次请求的自定义参数(2.0.0+),在拦截器中通过 efRcpConfig.getExtra(context.request) 获取
     */
    extra?: Record<string, Object>;
    /**
     * 本次请求的超时设置(2.0.0+),不传使用全局设置
     */
    timeout?: efRcpConfig.timeout;
    /**
     * 本次请求的代理设置(2.0.0+): 'system' | 'no-proxy' | rcp.WebProxy
     */
    proxy?: rcp.ProxyConfiguration;
```

* requestBaseParams post/put/get请求所需参数对象 - 继承所有commonParams参数(2.0.0有改动)

```
    /**
     * 请求参数 post/put
     */
    query?: Record<string, Object> | rcp.FormFields | rcp.MultipartFormFields | ESObject;
    /**
     * 解决post传参但是需要将参数拼接URL情况
     */
    isParams?: boolean;
    /**
     * 需要拼接到URL上的参数(2.0.0+),与 query 互不影响,可同时传URL参数和请求体
     */
    params?: Record<string, Object>;
```

> 2.0.0起params以及isParams拼接到URL上的参数会自动做encodeURIComponent编码,值为null/undefined的参数不拼接,1.x为原样拼接,如之前自行编码过请去掉,避免重复编码

* deleteParams delete请求所需参数对象 - 继承所有commonParams参数(1.0.3+)

```
    /**
     * 请求参数 delete
     */
    query: Record<string, Object> | ESObject = {};

```

* uploadParams 上传入参对象 - 继承所有commonParams参数(2.0.0有改动)

```
    /**
     * 上传文件字段
     */
    fileInfo: rcp.MultipartFormFields = {};
    /**
     * 断点续传参数(1.0.6+)
     */
    transferRange?: rcp.TransferRange = {};
    /**
     * 本次上传的进度回调(2.0.0+),优先于全局 setUploadEvent
     * progress 进度百分比 0-100,totalSize 总字节数,transferredSize 已传输字节数
     */
    onProgress?: (progress: number, totalSize: number, transferredSize: number) => void;
```

* downloadParams 下载入参对象 - 继承所有commonParams参数(2.0.0有改动)

```
    /**
     * 下载文件名 - 保存到 filesDir/fileName
     */
    fileName: string = '';
    /**
     * 自定义保存的完整路径(2.0.0+),传入后忽略 fileName,目录不存在会自动创建
     */
    filePath?: string;
    /**
     * 本次下载的进度回调(2.0.0+),优先于全局 setDownLoadEvent
     * progress 进度百分比 0-100,totalSize 文件总字节数(服务端未返回 content-length 时为 0),transferredSize 已下载字节数
     */
    onProgress?: (progress: number, totalSize: number, transferredSize: number) => void;
    /**
     * 收到响应头时回调(2.0.0+),开始下载时就能拿到文件大小
     * totalSize 文件大小(content-length),服务端未返回时为 -1;headers 响应头
     */
    onStart?: (totalSize: number, headers: rcp.ResponseHeaders) => void;
```

* streamParams 流式请求(sse/stream)入参对象 - 继承所有requestBaseParams参数(2.1.0+)

> 沿用全局baseURL、公共头、token、日志、拦截器;流式请求不显示Loading
> 超时默认值:连接超时沿用全局设置,总时长(timeout.transferMs)默认10分钟,空闲超时(idleTimeout)默认60秒

```
    /**
     * 请求方式,不传时:有 query 用 POST(JSON请求体),没有 query 用 GET
     */
    method?: 'GET' | 'POST' | 'PUT' | 'PATCH' | 'DELETE';
    /**
     * 空闲超时(毫秒),超过这么久没有收到任何数据(包括心跳)就判定为超时,默认 60000
     */
    idleTimeout?: number;
    /**
     * 是否携带全局 token,默认 true;调用第三方服务(如大模型接口)时可传 false,避免泄露自己服务的 token
     */
    withToken?: boolean;
```

* sseEvent SSE请求的回调,只有onMessage必填(2.1.0+)

```
    //连接成功(收到2xx响应头),API18/19上系统拿不到状态码时statusCode为0
    onOpen?: (statusCode: number, headers: rcp.ResponseHeaders) => void;
    //收到一条消息,[DONE]结束标记和:开头的心跳不会回调;msg.data为内容,msg.json()可直接解析JSON
    onMessage: (msg: EfSseMessage) => void;
    //出错:非2xx时err.code为HTTP状态码,err.message为服务端返回的内容;超时、断网、中途断开时为系统错误码;主动取消不会回调
    onError?: (err: EfRcpError) => void;
    //结束:正常结束、出错、取消都会回调且只回调一次,适合在这里关闭"生成中"状态
    onClose?: () => void;
```

* streamEvent 原始流式请求的回调,用于不是SSE格式的流式接口(如NDJSON、纯文本流)(2.1.0+)

```
    onOpen?: (statusCode: number, headers: rcp.ResponseHeaders) => void;
    //收到一段原始字节
    onData?: (chunk: ArrayBuffer) => void;
    //收到一段文本(按UTF-8解码,汉字被拆在两个分块中间也不会乱码)
    onText?: (text: string) => void;
    onError?: (err: EfRcpError) => void;
    onClose?: () => void;
```

* isConvertError 请求失败时error.message是否返回响应原文(2.0.0有改动)

```
  export let isConvertError: boolean = false;
```

> 1.x为响应转换JSON失败时是否返回结果字符串;2.0.0起非JSON的文本响应会直接以字符串返回到data,该开关只控制非2xx时error.message是否为响应原文

* ignoreNull 是否忽略请求参数中值为 null/undefined 的字段(2.0.0+),通过 efRcp.ignoreNullParams() 开启

```
  export let ignoreNull: boolean = false;
```

* getExtra 获取单个请求的自定义参数extra(2.0.0+),在自定义拦截器中使用,请求结束后自动清理

```
  export function getExtra(request: rcp.Request): Record<string, Object> | undefined;
```

##### 2.efRcp工具类(2.0.0有改动)

* getInstance 懒汉模式获取EfRcp类单例

* newInstance 创建一个新的独立实例(2.0.0+) - 适用于连接多个服务、不同配置以及在@Concurrent子线程中请求,配合new EfRcpClientApi(实例)使用,详见下方多实例示例

* create 创建session对象 如业务某些地方需要根据参数重新创建session则可多次调用,默认只需要调用一次

* builder 获取构建后的session对象

* setBaseURL 设置全局请求地址前缀 - 设置后需要调用create重新创建,可批量链式调用后最后再去create

* enableLogInterceptor 是否启用日志拦截器 - 设置后需要调用create重新创建,可批量链式调用后最后再去create

> 2.0.0起日志带[请求ID]前缀和耗时,Form/Multipart/对象入参可正常打印

* addCustomInterceptors 添加用户自定义拦截器 - 可添加多个 - 设置后需要调用create重新创建,可批量链式调用后最后再去create

> 2.0.0起同一个拦截器实例只添加一次,内置拦截器重复设置只保留最后一次,不会重复执行

* addCommonHeaders 添加公共的header - 设置后需要调用create重新创建,可批量链式调用后最后再去create

* addCommonCookies 添加公共的cookie - 设置后需要调用create重新创建,可批量链式调用后最后再去create

* setConfig 全部自定义session配置 - 特殊场景如efRcp所有默认配置均不满足开发需求，则全部自定义并设置

  > 注意调用完setConfig后必须调用create方法重新创建session对象,否则配置不生效

* addSysCodeEvent 添加统一的系统框架级别编码拦截操作(1.0.1有改动) - 设置后需要调用create重新创建,可批量链式调用后最后再去create

* addBusinessCodeEvent 添加统一的业务级别编码拦截操作(1.0.1+) - 设置后需要调用create重新创建,可批量链式调用后最后再去create

> 2.0.0起businessCodeName支持字符串/数字/布尔类型的code,以及a.b形式的路径

* addCryptoEvent 添加自定义加解密拦截 - 设置后需要调用create重新创建,可批量链式调用后最后再去create

* setTimeOut 设置超时时间 - 设置后需要调用create重新创建,可批量链式调用后最后再去create

* setSessionListener 设置会话监听 - 设置后需要调用create重新创建,可批量链式调用后最后再去create

* setUploadEvent 设置上传进度操作 - 设置后需要调用create重新创建,可批量链式调用后最后再去create

* setDownLoadEvent 设置下载进度操作 - 设置后需要调用create重新创建,可批量链式调用后最后再去create

* addSecurity 设置证书 - 设置后需要调用create重新创建,可批量链式调用后最后再去create

* disableLoading 禁用全局加载框 - 设置后无需重新创建

> 1.0.6+支持传入变量来控制是否启用，且无需再次create

* setLoadingContent 更改全局默认loading的提示内容 - 设置后无需重新创建(2.0.0有改动) - 支持ResourceStr,如$r('app.string.loading')

* setLoadingImg 更改全局默认loading的图片- 全局builder,内容业务自行传入,只支持gif动图,不支持内部使用状态变量

* enableLottie 启用loading加载使用lottie动画 - 设置后无需重新创建

* setLottieAnimation 设置lottie动画 - 设置后无需重新创建

* setDNS 设置DNS相关配置 - 设置后需要调用create重新创建,可批量链式调用后最后再去create

* efRcp 抛出的全局efRcp对象,可链式调用

* convertError 将异常结果转换(2.0.0有改动) - 2.0.0起为true时非2xx的error.message为响应原文,详见efRcpConfig.isConvertError

* setLoadingBuilder 设置自定义Loading弹框内容样式(1.0.8+)

* addCodeEvent 添加系统以及业务编码同时监听(1.0.8+) - 设置后需要调用create重新创建,可批量链式调用后最后再去create
    * businessCodeName 支持数字/字符串/布尔类型的业务编码,以及 `data.code` 形式的路径(2.0.0+)
    * listener(sysCode, busCode):sysCode 为HTTP状态码;HTTP非2xx且响应中没有业务编码时 busCode 为 null

> 拦截器(addCodeEvent、addBusinessCodeEvent、enableLogInterceptor、addCustomInterceptors等)在create时固定,之后再添加不会生效。2.1.1起这种情况发请求时会打印一条警告日志

* setProxy 设置全局代理(2.0.0+) - 'system' 跟随系统 | 'no-proxy' 不使用代理 | rcp.WebProxy 自定义代理 - 设置后需要调用create重新创建,可批量链式调用后最后再去create

* ignoreNullParams 去除JSON请求体和普通表单中值为null/undefined的字段(2.0.0+) - 只处理第一层,默认传true,设置后无需重新创建

##### 3.efRcpClientApi工具类(2.0.0有改动)

> 该工具类提供统一简化各种请求方式

> 2.0.0起响应处理重写(不兼容1.x):非2xx统一返回error且error.code为HTTP状态码;网络异常/超时/取消也放在error中,不再抛异常;
> 成功时按原样返回data,false/0/null/数组均为正常结果,204或空响应体data为undefined,text类型返回字符串,图片/文件流等返回ArrayBuffer;
> 1.x中错误页面可能被当作data返回,升级后请以error判断请求是否失败

* constructor 构造函数(2.0.0+)

```
    //参数说明
    constructor(instance?: EfRcp)
    //instance efRcp实例,不传使用全局单例efRcp;多实例/子线程场景传入EfRcp.newInstance()创建的实例
    //efRcpClientApi 即为 new EfRcpClientApi() 绑定全局单例的对象
```

* post请求 json格式 async/await 方式

```
    //参数说明
    async post<E>(postParam: efRcpConfig.requestBaseParams, cls?: ClassConstructor<E>,securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<E>>
    //postParam post请求所需参数,详见efRcpConfig.requestBaseParams
    //cls 需要返回的泛型对象,内部会做类型转换，转换后泛型的方法调用不会报错,嵌套对象时只有第一层生效
    //securityCfg 本次请求是否需要更换证书 - 证书对象,详见efRcpConfig.securityCfg
    //EfRcpResponse<E> 为响应结果对象,请求成功数据存入data字段，请求失败存入error字段，如有场景需要判断系统框架级别error则获取使用

```

* postForm请求 async/await 方式

```
    //参数说明   参数为form格式
    async postForm<E>(postParam: efRcpConfig.requestBaseParams, cls?: ClassConstructor<E>,securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<E>>
    //postParam post请求所需参数,详见efRcpConfig.requestBaseParams
    //cls 需要返回的泛型对象,内部会做类型转换，转换后泛型的方法调用不会报错,嵌套对象时只有第一层生效
    //securityCfg 本次请求是否需要更换证书 - 证书对象,详见efRcpConfig.securityCfg
    //EfRcpResponse<E> 为响应结果对象,请求成功数据存入data字段，请求失败存入error字段，如有场景需要判断系统框架级别error则获取使用

```

* postMultipartForm请求 async/await 方式 (1.0.2+)

```
    //参数说明   参数为MultipartForm格式
    async postMultipartForm<E>(postParam: efRcpConfig.requestBaseParams, cls?: ClassConstructor<E>,securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<E>>
    //postParam post请求所需参数,详见efRcpConfig.requestBaseParams
    //cls 需要返回的泛型对象,内部会做类型转换，转换后泛型的方法调用不会报错,嵌套对象时只有第一层生效
    //securityCfg 本次请求是否需要更换证书 - 证书对象,详见efRcpConfig.securityCfg
    //EfRcpResponse<E> 为响应结果对象,请求成功数据存入data字段，请求失败存入error字段，如有场景需要判断系统框架级别error则获取使用
```

* get请求 async/await 方式(2.0.0有改动)

```
    //参数说明 格式为  getXXXX/id/name/xxxx 或通过params传参
    async get<E>(getParam: efRcpConfig.requestBaseParams, cls?: ClassConstructor<E>,securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<E>>
    //getParam get请求所需参数,详见efRcpConfig.requestBaseParams,2.0.0起由commonParams改为requestBaseParams,可通过params拼接URL参数
    //cls 需要返回的泛型对象,内部会做类型转换，转换后泛型的方法调用不会报错,嵌套对象时只有第一层生效
    //securityCfg 本次请求是否需要更换证书 - 证书对象,详见efRcpConfig.securityCfg
    //EfRcpResponse<E> 为响应结果对象,请求成功数据存入data字段，请求失败存入error字段，如有场景需要判断系统框架级别error则获取使用

```

* put请求 async/await 方式

```
    //参数说明
    async put<E>(putParam: efRcpConfig.requestBaseParams, cls?: ClassConstructor<E>,securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<E>>
    //putParam put请求所需参数,详见efRcpConfig.requestBaseParams
    //securityCfg 本次请求是否需要更换证书 - 证书对象,详见efRcpConfig.securityCfg
    //EfRcpResponse<E> 为响应结果对象,请求成功数据存入data字段，请求失败存入error字段，如有场景需要判断系统框架级别error则获取使用

```

* putForm请求 async/await 方式(1.0.9+)

```
    //参数说明   参数为form格式
    async putForm<E>(putParam: efRcpConfig.requestBaseParams, cls?: ClassConstructor<E>,securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<E>>
    //putParam put请求所需参数,详见efRcpConfig.requestBaseParams
    //cls 需要返回的泛型对象,内部会做类型转换，转换后泛型的方法调用不会报错,嵌套对象时只有第一层生效
    //securityCfg 本次请求是否需要更换证书 - 证书对象,详见efRcpConfig.securityCfg
    //EfRcpResponse<E> 为响应结果对象,请求成功数据存入data字段，请求失败存入error字段，如有场景需要判断系统框架级别error则获取使用
```

* delete请求 async/await 方式(1.0.3有改动)

```
    //参数说明
    async delete<E>(deleteParam: efRcpConfig.deleteParams, cls?: ClassConstructor<E>,securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<E>>
    //deleteParam delete请求所需参数,详见efRcpConfig.deleteParams
    //cls 需要返回的泛型对象,内部会做类型转换，转换后泛型的方法调用不会报错,嵌套对象时只有第一层生效
    //securityCfg 本次请求是否需要更换证书 - 证书对象,详见efRcpConfig.securityCfg
    //EfRcpResponse<E> 为响应结果对象,请求成功数据存入data字段，请求失败存入error字段，如有场景需要判断系统框架级别error则获取使用

```

* deleteForm请求 async/await 方式(2.0.0+)

```
    //参数说明   参数为form格式
    async deleteForm<E>(deleteParam: efRcpConfig.requestBaseParams, cls?: ClassConstructor<E>,securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<E>>
    //deleteParam delete请求所需参数,详见efRcpConfig.requestBaseParams,isParams为true时参数拼接到URL
    //cls 需要返回的泛型对象,内部会做类型转换，转换后泛型的方法调用不会报错,嵌套对象时只有第一层生效
    //securityCfg 本次请求是否需要更换证书 - 证书对象,详见efRcpConfig.securityCfg
    //EfRcpResponse<E> 为响应结果对象,请求成功数据存入data字段，请求失败存入error字段，如有场景需要判断系统框架级别error则获取使用
```

* patch请求 async/await 方式

```
    //参数说明
    async patch<E>(patchParam: efRcpConfig.requestBaseParams, cls?: ClassConstructor<E>,securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<E>>
    //patchParam patch请求所需参数,详见efRcpConfig.requestBaseParams
    //cls 需要返回的泛型对象,内部会做类型转换，转换后泛型的方法调用不会报错,嵌套对象时只有第一层生效
    //securityCfg 本次请求是否需要更换证书 - 证书对象,详见efRcpConfig.securityCfg
    //EfRcpResponse<E> 为响应结果对象,请求成功数据存入data字段，请求失败存入error字段，如有场景需要判断系统框架级别error则获取使用

```

* cancel请求 async/await 方式(2.0.0有改动)

```
    //参数说明
    async cancel(url: string)
    //url 为待取消请求的url,可传完整地址(含单个请求的baseURL和URL参数),也可传不带baseURL的地址
```

* uploadFile 统一的上传请求MultipartFormFields形式 async/await 方式

```
    //参数说明
    async uploadFile<E>(uploadParam: efRcpConfig.uploadParams, cls?: ClassConstructor<E>,securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<E>>
    //uploadParam 上传文件所需参数,详见efRcpConfig.uploadParams
    //cls 需要返回的泛型对象,内部会做类型转换，转换后泛型的方法调用不会报错,嵌套对象时只有第一层生效
    //securityCfg 本次请求是否需要更换证书 - 证书对象,详见efRcpConfig.securityCfg
    //EfRcpResponse<E> 为响应结果对象,请求成功数据存入data字段，请求失败存入error字段，如有场景需要判断系统框架级别error则获取使用

```

* downloadFile 统一的下载请求 async/await 方式(2.0.0有改动)

```
    //参数说明
    async downloadFile(downloadParam: efRcpConfig.downloadParams, securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<string>>
    //downloadParam 下载文件所需参数,详见efRcpConfig.downloadParams
    //securityCfg 本次请求是否需要更换证书 - 证书对象,详见efRcpConfig.securityCfg
    //EfRcpResponse<string> 为响应结果对象,下载成功data为文件保存的完整路径，失败存入error字段并删除残留文件

```

* downloadStream 统一的下载请求 async/await 方式(2.0.0有改动)

```
    //参数说明 - 保存流形式,调用方式与downloadFile一致
    async downloadStream(downloadParam: efRcpConfig.downloadParams, securityCfg?: efRcpConfig.securityCfg): Promise<EfRcpResponse<string>>
    //downloadParam 下载文件所需参数,详见efRcpConfig.downloadParams
    //securityCfg 本次请求是否需要更换证书 - 证书对象,详见efRcpConfig.securityCfg
    //EfRcpResponse<string> 为响应结果对象,下载成功data为文件保存的完整路径，失败存入error字段并删除残留文件

```

> 2.0.0起downloadFile/downloadStream去除泛型和cls参数,data为文件保存路径(不兼容1.x);
> 下载会携带token、公共header、证书配置和Loading,保存的文件已存在时会先删除再下载;未传filePath时保存到EfContext的filesDir下

* sse SSE流式请求(2.1.0+) - 大模型对话、服务端推送等 text/event-stream 接口

```
    //参数说明
    sse(sseParam: efRcpConfig.streamParams, sseEvent: efRcpConfig.sseEvent, securityCfg?: efRcpConfig.securityCfg): EfRcpCancel
    //sseParam 请求入参,详见efRcpConfig.streamParams,传了query默认用POST+JSON请求体
    //sseEvent 回调,详见efRcpConfig.sseEvent,onMessage必填
    //securityCfg 本次请求是否需要更换证书 - 证书对象,详见efRcpConfig.securityCfg
    //EfRcpCancel 取消函数,调用即取消请求(取消后只回调onClose,不回调onError)
```

> 按SSE规范解析:data/event/id/retry、多行data(用\n拼接)、\n/\r\n/\r三种换行、:开头的心跳注释、data为[DONE]时结束(之后的内容忽略);
> 非2xx时收完响应体再回调onError,error.code为HTTP状态码,error.message为服务端返回的内容;
> 已有的post/get等接口行为不变

* stream 原始流式请求(2.1.0+) - 不是SSE格式的流式接口,边收边回调

```
    //参数说明
    stream(streamParam: efRcpConfig.streamParams, streamEvent: efRcpConfig.streamEvent, securityCfg?: efRcpConfig.securityCfg): EfRcpCancel
    //streamParam 请求入参,详见efRcpConfig.streamParams
    //streamEvent 回调,详见efRcpConfig.streamEvent,onData为原始字节,onText为解码后的文本
    //EfRcpCancel 取消函数
```

* SSE示例(2.1.0+)

```
  import { efRcp, efRcpClientApi, EfRcpCancel, EfRcpError, EfSseMessage } from '@yunkss/ef_rcp';

  @Entry
  @Component
  struct SsePage {
    @State text: string = '';
    @State loading: boolean = false;
    private cancel?: EfRcpCancel;

    aboutToAppear(): void {
      //一般在EntryAbility中配置一次即可
      efRcp.setBaseURL('https://example.com').enableLogInterceptor().create();
    }

    build() {
      Column({ space: 12 }) {
        Button(this.loading ? '停止' : '开始').onClick(() => {
          if (this.loading && this.cancel) {
            this.cancel();
            return;
          }
          this.text = '';
          this.loading = true;
          //传了query默认POST,请求体为JSON
          const body: Record<string, Object> = { 'question': '你好' };
          this.cancel = efRcpClientApi.sse({ url: '/api/chat', query: body }, {
            onMessage: (msg: EfSseMessage) => {
              this.text += msg.data;
            },
            onError: (err: EfRcpError) => {
              this.text = `出错了:${err.code} ${err.message}`;
            },
            onClose: () => {
              this.loading = false;
            }
          });
        })
        Text(this.text)
      }.padding(20)
    }
  }
```

> 对接大模型(DeepSeek、通义千问、Kimi、Ollama等)推荐直接使用[ef_ai](https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Fef_ai),一行代码完成流式对话

* 原始流示例(2.1.0+)

```
  import { efRcpClientApi } from '@yunkss/ef_rcp';

  //NDJSON 每行一个JSON,自己按行切分
  let buffer = '';
  const cancel = efRcpClientApi.stream({ url: '/api/ndjson' }, {
    onText: (text: string) => {
      buffer += text;
      let index = buffer.indexOf('\n');
      while (index >= 0) {
        console.info('一行:' + buffer.substring(0, index));
        buffer = buffer.substring(index + 1);
        index = buffer.indexOf('\n');
      }
    },
    onClose: () => console.info('结束')
  });
```

* 初始化参数配置示例

> 请求相关的参数配置建议在Ability的onWindowStageCreate方法中配置部分已知的固定类型的

> 其余如拦截器等在使用时灵活配置即可,下方代码示例中有详细配置步骤,请查阅

> 可使用BuildProfile获取到当前运行的还是debug/qa/test/release等 然后设置不同的请求信息

```
  if(运行环境===debug){
    //关于rcp的配置
    efRcp
       //设置请求路径
      .setBaseURL("http://aliyunmr.com:18088")
      //启用打印日志
      .enableLogInterceptor()
      //更改loading文本
      .setLoadingContent('充值有大礼包...')
      //2.0.0起表示非2xx时error.message为响应原文,false则error.message为默认异常提醒
      .convertError(true)
      //设置一部分不需要从接口获取的常量公共头
      .addCommonHeaders({
        "platform": "HarmonyOS",
        "version": "V1.0.0"
      })
      //设置loading为gif图片
      // .setLoadingImg(wrapBuilder(loadingImg))
      //启动lottie  与setLoadingImg互斥不可同事使用
      .enableLottie()
      //设置自定义loading样式和内容
      .setLoadingBuilder(wrapBuilder(loadingBuilder))
      //添加系统以及业务编码监听
      .addCodeEvent({
        businessCodeName: 'csxErrorCode',
        listener: (sysCode, busCode) => {
          //此处解决弹框不出现问题
          this.getUIContext().runScopedTask(() => {
            ToastUtil.showToast(sysCode + '+++++++' + busCode);
          });
        }
      })
      //创建session对象,需要再设置为一系列操作后再调用，否则设置不生效,可在特殊情况处设置其他操作后重新创建session
      .create();
  }
  if(运行环境===qa){
    //关于rcp的配置
    efRcp
       //设置请求路径
      .setBaseURL("http://aliyunmr.com:18088")
      //更改loading文本
      .setLoadingContent('正式环境的loading...')
      //设置公共头
      .addCommonHeaders({
        "platform": "HarmonyOS",
        "version": "V1.0.1"
      })
      .enableLogInterceptor(false)  //设置为false即可关闭
      //设置loading为gif图片
      .setLoadingImg(wrapBuilder(loadingImg))
      //设置自定义loading样式和内容
      .setLoadingBuilder(wrapBuilder(loadingBuilder))
      //添加系统以及业务编码监听
      .addCodeEvent({
        businessCodeName: 'csxErrorCode',
        listener: (sysCode, busCode) => {
          //此处解决弹框不出现问题
          this.getUIContext().runScopedTask(() => {
            ToastUtil.showToast(sysCode + '+++++++' + busCode);
          });
        }
      })
      //创建session对象,需要再设置为一系列操作后再调用，否则设置不生效,可在特殊情况处设置其他操作后重新创建session
      .create();
  }
```

* 自定义loading样式示例(1.0.8+)

```

  //1.编写业务所需自定义样式，注意不可以使用传入变量
  @Builder
  function loadingBuilder() {
    Column() {
      Image($r("app.media.tLoading")).width(40)
      Text('11111...').fontColor('#fff')
    }
    .width('300px')
    .height('400px')
    .backgroundColor('#aa000000')
  }

  //2.在Ability或者需要的地方调用
  efRcp
  .setLoadingBuilder(wrapBuilder(loadingBuilder))
```

* 登录示例

```
  async login() {
    //此处模拟系统第一次调用接口,设置lottie加载动画
    //设置动画必须要加100ms的timer,原因为官方需要再canvas的onready方法后再设置动画
    //而点击时才创建窗口,故需要等窗口的dom原始绘制完，再进行动画创建
    setTimeout(() => {
      efRcp
        .setLottieAnimation((ctx: CanvasRenderingContext2D) => {
          lottie.destroy('2016');
          lottie.loadAnimation({
            container: ctx, // 渲染上下文
            renderer: 'canvas', // 渲染方式
            loop: true, // 是否循环播放,默认true
            autoplay: true, // 是否自动播放，默认true
            name: '2016', // 动画名称
            contentMode: 'Contain', // 填充的模式
            frameRate: 20, //设置animator的刷帧率为20
            //此处的动画只能是动画内容json格式，故需要将xxx.json放入rawfile中读取内容设置
            animationData: JSON.parse(this.lottieStr)
          })
        });
    }, 100)
    //登录  如果需要转换类型,则post后可不写类型,将类型传入到post方法的第二个入参
    let dto = await efRcpClientApi.post({
      url: '/api/eftool/login',
      query: {
        'account': 'efadmin',
        'pwd': '123456'
      },
      loadingTxt: '小的正在努力奋斗...'
    }, OutDTO<UserDTO>);//OutDTO<UserDTO>表示需要将返回结果转换为OutDTO<UserDTO>类型,则OutDTO的方法可以调用
    if (dto.data) {
      //dto.data.getXXX()  getXXX 方法此处不会报错
      //请求成功后将token存储在efRcpParams.tokenValue
      efRcpConfig.token.tokenValue = dto.data.getDataRow().token;
      efRcpConfig.token.tokenName = "Authorization";
      this.message = JSON.stringify(dto.data.getDataRow());
    }
    //else部分如果业务需要判断该系统异常则加,否则只判断dto.data即可
    else {
      this.message = dto.error?.message;
    }
```

* 切换baseURL示例(1.0.2+)

```
  async testChangeBaseURL() {
    let dto = await efRcpClientApi.get<string>({
      baseURL: 'https://gitee.com',
      url: '/yunkss/ef-tool/access/add_access_log',
    });
    this.message = JSON.stringify(dto);
  }
```

* post示例 json格式

```
   async postJSON() {
    let dto = await efRcpClientApi.post <OutDTO<UserDTO>>({
      url: '/api/eftool/post',
      isParams: true, //此处模拟虽然是post,但是需要将参数拼接url的特例
      query: {
        "nickName": "旺旺崔冰冰",
        "account": 'yunkss@163.com',
        "age": 12,
        "hobby": ["吃", "喝", "敲代码"],
        "sex": true
      }
    });
    this.message = JSON.stringify(dto);
  }
```

* post示例 form格式 - 附带重新设置某些参数如追加公共headers

```
  async postForm() {
    //此处演示某些场景需要获取到一些数据后再次设置session的配置
    efRcp
      .addCommonHeaders({
        //如此处需要从接口中获取公共参数如sign,后再去设置公共请求头
        "csxChange": "HarmonyOS1.1.1",
        "sign":"从接口获取的sign值"
      })
      .addSysCodeEvent({
        listener: (code: number) => {
          Logger.debug("---------addSysCodeEvent监听事件-----", code + "")
        }
      })
      .addBusinessCodeEvent({
        businessCodeName: 'csxErrorCode',
        listener: (codeValue) => {
          Logger.debug('---------addBusinessCodeEvent监听-----------', codeValue as string)
        }
      })
      //切记需要调用create重新创建session否则设置不生效
      .create();
    //登录
    let dto = await efRcpClientApi.postForm<OutDTO<UserDTO>>({
      url: '/api/eftool/postFormData',
      query: {
        "nickName": "旺旺崔冰冰",
        "account": 'yunkss@163.com',
        "age": 12,
        "hobby": ["吃", "喝", "敲代码"],
        "sex": true
      }
    });
    this.message = JSON.stringify(dto);
  }
```

* get示例

```
  async testGet() {
    let dto = await efRcpClientApi.get<OutDTO<string>>({
      url: '/api/eftool/get/122341',
      headers: {
        "testHeader": "111"
      },
      cookies: {
        "testCookie": "csx"
      }
    });
    this.message = JSON.stringify(dto);
  }
```

* get示例 URL参数(2.0.0+)

```
  async testGetParams() {
    let param = new efRcpConfig.requestBaseParams();
    param.url = '/api/eftool/get';
    //自动编码后拼接为 /api/eftool/get?name=%E5%B4%94&age=12
    let urlParams: Record<string, Object> = { 'name': '崔', 'age': 12 };
    param.params = urlParams;
    let dto = await efRcpClientApi.get<OutDTO<string>>(param);
    this.message = JSON.stringify(dto);
  }
```

* put示例

```
  async testPUT() {
    let dto = await efRcpClientApi.put<OutDTO<string>>({
      url: '/api/eftool/put',
      query: {
        "nickName": "旺旺崔冰冰",
        "account": 'yunkss@163.com',
        "age": 12,
        "hobby": ["吃", "喝", "敲代码"],
        "sex": true
      }
    });
    this.message = JSON.stringify(dto);
  }
```

* delete示例

```
  async testDelete() {
    let dto = await efRcpClientApi.delete<OutDTO<string>>({
      url: '/api/eftool/delete/5345345'
    });
    this.message = JSON.stringify(dto);
  }
```

```
  async testDeleteBody() {
    let dto = await efRcpClientApi.delete<OutDTO<string>>({
      url: '/api/eftool/deleteBody',
      query: {
        "id": "1111111"
      }
    });
    this.message = JSON.stringify(dto);
  }
```

* deleteForm示例(2.0.0+)

```
  async testDeleteForm() {
    let param = new efRcpConfig.requestBaseParams();
    param.url = '/api/eftool/deleteForm';
    let query: Record<string, Object> = { 'id': '1111111' };
    param.query = query;
    let dto = await efRcpClientApi.deleteForm<OutDTO<string>>(param);
    this.message = JSON.stringify(dto);
  }
```

* cancel示例

```
  async testCancel() {
    let dto = await efRcpClientApi.post <OutDTO<UserDTO>>({
      url: '/api/eftool/post',
      query: {
        "nickName": "旺旺崔冰冰",
        "account": 'yunkss@163.com',
        "age": 12,
        "hobby": ["吃", "喝", "敲代码"],
        "sex": true
      }
    });
    await efRcpClientApi.cancel('/api/eftool/post');
  }
```

* patch 示例

```
  async testPATCH() {
    let dto = await efRcpClientApi.patch<OutDTO<string>>({
      url: '/api/eftool/patch/12306',
      query: {
        "nickName": "旺旺崔冰冰",
        "account": 'yunkss@163.com',
        "age": 12,
        "hobby": ["吃", "喝", "敲代码"],
        "sex": true
      }
    });
    this.message = JSON.stringify(dto);
  }
```

* 上传示例

```
    上传进度在如下处
    .setUploadEvent({
        onUploadProgress: (progress) => {
          Logger.debug("---------测试上传进度----------", progress + "%")
        }
    })
```

```
  //此处演示需要使用上传进度时再去设置,全局只需要设置一次即可
   efRcp
   .setUploadEvent({
     onUploadProgress: (progress) => {
       Logger.debug("---------测试上传进度----------", progress + "%")
     }
   })
   //切记需要调用create重新创建session否则设置不生效
   .create();
   let arr = EfContext.getContext().resourceManager.getMediaContentSync($r("app.media.abc").id);
    //上传
    let dto =
      await efRcpClientApi.uploadFile<OutDTO<string>>({
        url: '/api/eftool/upload',
        fileInfo: {
          "file": {
            contentType: 'multipart/form-data',
            remoteFileName: 'newRcp.png',
            contentOrPath: {
              content: buffer.from(arr).buffer
            }
          }
        }
      });
    this.message = JSON.stringify(dto);
```

```
  //2.0.0+ 单个请求设置上传进度,优先于全局setUploadEvent
  let param = new efRcpConfig.uploadParams();
  param.url = '/api/eftool/upload';
  param.fileInfo = {
    "file": {
      contentType: 'multipart/form-data',
      remoteFileName: 'newRcp.png',
      contentOrPath: {
        content: buffer.from(arr).buffer
      }
    }
  };
  param.onProgress = (progress: number, totalSize: number, transferredSize: number) => {
    Logger.debug("---------测试上传进度----------", progress + "%")
  };
  let dto = await efRcpClientApi.uploadFile<OutDTO<string>>(param);
```

* 下载示例(2.0.0有改动)

```
    下载进度在如下处
    .setDownLoadEvent({
        onDownloadProgress: (progress) => {
          Logger.debug("---------测试下载进度----------", progress + "%")
        }
    })
```

```
  //此处演示需要使用下载进度时再去设置,全局只需要设置一次即可
  efRcp
  .setDownLoadEvent({
    onDownloadProgress: (progress) => {
      Logger.debug("---------测试下载进度----------", progress + "%")
    }
  })
  //切记需要调用create重新创建session否则设置不生效
  .create();
  async testDownloadStream() {
    //2.0.0起去除泛型,dto.data为文件保存路径
    let dto =
      await efRcpClientApi.downloadStream({
        url: '/api/eftool/download/13c79c32-c291-429b-a1a9-e6ae2cb0b635-IMG_010.png',
        fileName: 'abc.jpg'
      });
    this.message = JSON.stringify(dto);
  }
```

```
  async testDownloadFile() {
    //2.0.0起去除泛型,dto.data为文件保存路径
    let dto =
      await efRcpClientApi.downloadFile({
        url: '/api/eftool/download/ddbab76c-6d73-4ba8-8efc-9e5264ade01a-newRcp.png',
        fileName: 'csx1.png'
      })
    this.message = JSON.stringify(dto);
  }
```

```
  //2.0.0+ 自定义保存路径、开始下载时获取文件大小、单个请求设置下载进度
  async testDownloadPath() {
    let param = new efRcpConfig.downloadParams();
    param.url = '/files/big.zip';
    //可选,完整保存路径(含文件名),目录不存在会自动创建;不传则保存到 filesDir/fileName
    param.filePath = EfContext.getContext().filesDir + '/download/big.zip';
    param.onStart = (totalSize: number) => {
      Logger.debug("---------文件大小----------", totalSize + "")
    };
    param.onProgress = (progress: number, totalSize: number, transferredSize: number) => {
      Logger.debug("---------测试下载进度----------", progress + "%")
    };
    let dto = await efRcpClientApi.downloadFile(param);
    if (dto.data) {
      //dto.data 为文件保存路径
    }
  }
```

* 单个请求的超时、代理、Loading示例(2.0.0+)

```
  async testSlow() {
    let param = new efRcpConfig.requestBaseParams();
    param.url = '/api/slow';
    let t = new efRcpConfig.timeout();
    t.transferMs = 60000;
    //大文件上传等场景单独加长超时,不传使用全局设置
    param.timeout = t;
    //也可以传 'system' 或 rcp.WebProxy
    param.proxy = 'no-proxy';
    //单个请求关闭Loading
    param.loading = false;
    let dto = await efRcpClientApi.get<OutDTO<string>>(param);
  }

  //全局设置
  efRcp.setProxy('system').ignoreNullParams().setLoadingContent($r('app.string.loading')).create();
```

* 拦截器读取单个请求自定义参数示例(2.0.0+)

```
  class TagInterceptor implements rcp.Interceptor {
    async intercept(context: rcp.RequestContext, next: rcp.RequestHandler): Promise<rcp.Response> {
      //请求结束后自动清理
      const extra = efRcpConfig.getExtra(context.request);
      return next.handle(context);
    }
  }

  efRcp.addCustomInterceptors([new TagInterceptor()]).create();

  let param = new efRcpConfig.requestBaseParams();
  param.url = '/api/order';
  let extra: Record<string, Object> = { 'tag': 'order' };
  param.extra = extra;
  await efRcpClientApi.get<Order>(param);
```

* 多实例与子线程示例(2.0.0+)

> efRcpClientApi仍是默认单例,需要多个baseURL/配置,或者在子线程里请求时,新建实例

```
  const other = EfRcp.newInstance().setBaseURL('https://other.example.com').create();
  const otherApi = new EfRcpClientApi(other);
  await otherApi.get<boolean>({ url: '/ping' });
```

> 子线程中拿不到主线程的单例,需自行创建实例;@Concurrent函数所在文件**只能引入@yunkss/ef_rcp**,不能引入@yunkss/eftool总包(会把UI模块带进子线程导致报错);子线程中没有UI,不会显示Loading

```
  // RcpWorker.ets
  import { EfRcp, EfRcpClientApi } from '@yunkss/ef_rcp';

  @Concurrent
  export async function requestInWorker(baseURL: string): Promise<string> {
    const inst = EfRcp.newInstance().setBaseURL(baseURL).create();
    const api = new EfRcpClientApi(inst);
    const res = await api.get<boolean>({ url: '/api/test/bool/true' });
    return `data=${res.data} status=${res.statusCode}`;
  }

  // 页面中
  const result = await taskpool.execute(requestInWorker, 'https://example.com') as string;
```

##### 4.EfRcpError工具类(2.0.0有改动)

* 字段

```
  /**
   * 编码
   */
  code: number;
  /**
   * 名称
   */
  name: string;
  /**
   * 消息
   */
  message: string;
  /**
   * 堆栈信息
   */
  stack?: string | undefined;
```

> 2.0.0起非2xx时code为HTTP状态码;网络异常、超时、取消时code为系统错误码(无则为-1)

* toString 转换成json字符串

* getCode 获取错误码

* getName 获取错误名称

* getMessage 获取错误提示

##### 5.EfRcpResponse工具类(2.0.0有改动)

```
  /**
   * 请求成功返回的数据
   */
  data?: E;

  /**
   * 请求失败返回的系统框架级错误信息 - 如连接超时,400，401，403，500等
   */
  error?: EfRcpError;

  /**
   * HTTP状态码(2.0.0+),请求未到达服务端(如超时、断网)时为空
   */
  statusCode?: number;

  /**
   * 响应头(2.0.0+)
   */
  headers?: rcp.ResponseHeaders;
```

> 2.0.0起data可能为false/0/null,204或空响应体时为undefined,判断请求是否成功请使用error而不是data

```
  const res = await efRcpClientApi.get<User>({ url: '/user/1' });
  if (res.error) {
    console.error(`${res.error.code} ${res.error.message}`);
  } else {
    console.info(`${res.statusCode} ${JSON.stringify(res.headers)} ${res.data?.name}`);
  }
```

## [eftool](https://ohpm.openharmony.cn/#/cn/detail/@yunkss%2Feftool)工具类ohpm地址

## star `ef_rcp` 希望您可以动一动小手点点小⭐⭐

## 👴希望大家如有好的需求踊跃提交,如有问题请前往gitee提交issue，我闲暇时间会扩充与修复优化