## 目标
- 在 `lib/main.dart` 构建短信列表与发送 UI
- 通过 MethodChannel 调用 Android 原生：读取短信与发送短信
- 正确处理运行时权限（`READ_SMS`、`SEND_SMS`）并给出失败提示

## 总体方案
- 约定一个通道名：`com.example.sms_helper/sms`
- 方法：`hasPermissions`、`requestPermissions`、`listSms`、`sendSms`
- Flutter 侧统一封装调用与错误处理，原生侧完成权限检查、短信查询与发送

## Flutter 侧改动（`lib/main.dart`）
- 建立 `MethodChannel`：`const MethodChannel('com.example.sms_helper/sms')`
- 启动时检查权限：`hasPermissions` → 不足则调用 `requestPermissions`
- UI：
  - 顶部 `TabBar`：收件箱（inbox）、已发送（sent）、草稿（draft）
  - 中间 `ListView` 显示短信（分页或下拉刷新）
  - 底部/浮动按钮：打开对话框输入手机号与内容，调用 `sendSms`
- 封装调用：
  - `Future<List<Sms>> listSms(box, {limit, offset, address, query})`
  - `Future<bool> sendSms(address, body)`
  - 失败场景弹出对话框或 `SnackBar`

## Android 原生改动（`android/app/src/main/java/com/example/sms_helper/MainActivity.java`）
- 在 `configureFlutterEngine(FlutterEngine flutterEngine)` 中注册 `MethodChannel`
- 权限：
  - `hasPermissions`：检查 `READ_SMS` 与 `SEND_SMS`
  - `requestPermissions`：调用 `ActivityCompat.requestPermissions`，在 `onRequestPermissionsResult` 中回传结果
- 读取短信：
  - 使用 `ContentResolver` 查询 `Telephony.Sms.CONTENT_URI`
  - 通过 `type` 过滤：`1` 收件箱、`2` 已发送、`3` 草稿
  - 字段：`_id`、`address`、`body`、`date`、`read`、`type`
  - 排序：`date DESC`（分页优先在 Flutter 端切片，避免设备对 `LIMIT/OFFSET` 支持不一致）
- 发送短信：
  - 使用 `SmsManager.getDefault()`
  - 长短信：`divideMessage` + `sendMultipartTextMessage`
  - 调用前再次校验 `SEND_SMS` 权限，失败则返回错误

## Manifest 权限（仅 Android）
- 在 `AndroidManifest.xml` 增加：
  - `<uses-permission android:name="android.permission.READ_SMS" />`
  - `<uses-permission android:name="android.permission.SEND_SMS" />`
- 可选（未来需要接收新短信时）：`RECEIVE_SMS`

## 接口与返回数据约定
- `hasPermissions()` → `{ readSms: bool, sendSms: bool }`
- `requestPermissions()` → 与上同结构
- `listSms({ box, limit?, offset?, address?, query? })` → `List<Map>`：
  - `id: String`、`address: String`、`body: String`、`date: int(ms)`、`read: int(0/1)`、`type: int`
- `sendSms({ address, body })` → `{ success: bool, error?: String }`

## 关键代码草图（无第三方依赖）
- Java：
  - `configureFlutterEngine` 注册通道
  - `onMethodCall` 分发到 `hasPermissions` / `requestPermissions` / `listSms` / `sendSms`
  - `onRequestPermissionsResult` 将结果回传给挂起的 `MethodChannel.Result`
  - 查询：`getContentResolver().query(Telephony.Sms.CONTENT_URI, projection, selection, args, "date DESC")`
  - 发送：`SmsManager.getDefault().sendTextMessage(address, null, body, null, null)` 或分段
- Dart：
  - `MethodChannel.invokeMethod` 对应四个方法
  - 将 `List<Map>` 映射为 `Sms` 模型并渲染列表

## UI/交互细节
- 首次进入：若权限不足，弹窗说明用途并触发请求；被拒绝后显示入口再次尝试
- 列表：支持下拉刷新；可点击短信查看详情
- 发送：手机号与内容校验（非空、长度限制），发送后 toast 提示

## 验证与测试
- 真机（含 SIM 卡）验证：
  - 权限申请流程、拒绝与再次请求
  - 读取三类短信是否正常、排序是否正确
  - 发送短/长短信是否成功，是否出现在“已发送”
- 异常用例：无权限、无短信、发送失败（无信号/欠费）

## 兼容性与注意事项
- 多卡设备默认使用主卡（`getDefault()`）；后续可扩展选择卡槽
- 目标/编译 SDK 33+ 兼容；Play 上线需遵守短信权限合规（本地调试不受限）
- 不在 iOS 实现，Dart 侧对 iOS 返回 `UnimplementedError`

## 交付内容
- 更新 `MainActivity.java` 完成通道与原生逻辑
- 更新 `AndroidManifest.xml` 增加权限
- 更新 `lib/main.dart` 构建 UI、封装调用、权限引导
