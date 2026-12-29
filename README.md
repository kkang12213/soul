# Soul · 社交应用本地开发版

基于 [AlicoChat](https://github.com/ven-coder/alico-chat) 二次开发，保留原项目与 SmartAdmin 的 MIT 许可证。

- alico-chat-flutter 包含 Android 本地入口 lib/local.dart、动态、私聊、礼物、会员、模拟充值和 WebRTC 音视频。
- alico-chat-app-api 包含 Kotlin 服务端及 MySQL 脚本。空测试库依次导入 alico_chat.sql、local-social.sql、local-shop.sql、local-live.sql、local-recharge.sql、local-hub.sql、local-features.sql、local-service-features.sql、local-account-chat.sql、local-economy.sql、local-controls.sql、local-ads.sql、local-ad-plans.sql、local-ad-placements.sql、local-sms.sql。基础脚本会重建表，禁止在已有业务库执行。
- alico-chat-admin 包含 Java 管理服务与 Vue 3 前端。管理库单独初始化。示例员工、登录日志、账号和个人数据已排除，管理员需自行初始化。

## 公开版本配置

这是源码快照。仅用于隔离的本地测试，开发登录、模拟支付、推送与通话未按公网生产环境加固。请勿将本地接口暴露到公网。

配置 MySQL、Redis、邮件和 APP_JWT_SECRET，并按 application.properties 与对应环境 YAML 注入参数。使用上游 OSS 时配置 OSS_ROLE_ARN 和存储参数。管理端如使用原有 API 编码功能，需配对配置 ADMIN_AES_KEY、ADMIN_SM4_KEY 和前端 VITE_ADMIN_AES_KEY、VITE_ADMIN_SM4_KEY。前端配置可见，不能存放服务端私密凭证。

[体验说明](本地体验.md) · [接口文档](本地接口.md) · [后台运营](后台运营.md)

启动脚本依赖已配置开发机上的运行目录、构建产物、模拟器及 ntfy，克隆仓库后需自行准备。仓库不包含运行数据、登录凭据、测试 APK 或本机服务包。
