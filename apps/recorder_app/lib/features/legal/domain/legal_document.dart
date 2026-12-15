/// App 内自带的法律文本。不依赖官网：审核和用户阅读都不能卡在网络和域名上。
///
/// 注意：App Store Connect 的「隐私政策网址」仍然要填一个公网可访问的地址，
/// 那是元数据里的必填项，和这里的页面是两回事。
enum LegalDocument { privacy, terms }
