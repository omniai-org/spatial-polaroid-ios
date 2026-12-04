# SpatialPolaroid · 空间拍立得

用相机拍摄后，相纸会从下方出现并显影。倾斜手机或拖动相纸，随后可把原图和四秒 MP4 保存到照片并分享短片。

取景页点「翻转」切换前后摄像头，点「相册」可选一张已有照片，走同样的空间显影和播放流程。相册选择使用系统照片选择器，无需授予整库读取权限。相机拍摄可保存原图和短片，相册照片可单独保存短片。

仅限非商业研究。照片在设备上处理。项目独立开发，与 Apple 无关联。

短片导出保留照片比例，在 1080p 画布范围内用原图细节重采样现有的深度网格。拍摄原图按相机输出保存。

## 权重下载

模型页提供许可、版本和完整文件列表。Hugging Face 需要先在模型页接受许可，再使用账户的读取权限。 [Hugging Face 模型页](https://huggingface.co/Omni-AI-org/spatial-polaroid-sharp-768) · [ModelScope 模型页](https://www.modelscope.cn/models/omniai.org/spatial-polaroid-sharp-768)

| 文件 | 下载 |
| --- | --- |
| `sharp-768-group4.mlmodelc.tar` | [Hugging Face](https://huggingface.co/Omni-AI-org/spatial-polaroid-sharp-768/resolve/main/sharp-768-group4.mlmodelc.tar) · [ModelScope](https://www.modelscope.cn/models/omniai.org/spatial-polaroid-sharp-768/resolve/master/sharp-768-group4.mlmodelc.tar) |

权重为 SHARP 的衍生模型，仅供非商业研究。手动下载时请同时保留模型仓库中的 `LICENSE_MODEL`。

## 编译和签名

1. 使用 Xcode 16 或更新版本，以及 XcodeGen。目标为 iOS 18+ iPhone。
2. 默认从 GitHub 解析固定提交的 Swift Package。若要本地联调，把 `project.yml` 中 SDK 的 `url` 和 `revision` 两行换成 `path: ../SharpSpatialSDK`。
3. 在本目录运行 `xcodegen generate`，打开 `SpatialPolaroid.xcodeproj`。在 Signing & Capabilities 中选择自己的团队和 Bundle ID，选择 iPhone 后运行。导出 IPA 时通过 Xcode Product → Archive → Distribute App 选择适合的签名方式。
4. 首次启动阅读 SHARP 许可并同意。

| 权重方式 | 编译前准备 |
| --- | --- |
| 在线下载 | 在 `Config/ModelRelease.json` 配置 Hugging Face 和 ModelScope。可指定下载站点，或选择自动模式在首站失败后切换备用站。受限镜像需要先在对应模型页同意许可，再在 App 中输入访问令牌。 |
| 离线内置 | 从 SDK 的 GitHub Release 下载备份 ZIP，将 `model.tar` 和 `LICENSE_MODEL` 放进 `Config/BundledModel/`，把匹配的 `ModelRelease.json` 放进 `Config`，重新运行 `xcodegen generate`。用户同意后，App 在本机校验并安装。 |

三指轻点打开计时面板并导出 CSV。设备安装与权重发布的完整步骤见 [SDK 发布说明](https://github.com/omniai-org/spatial-polaroid-ios-sdk/blob/main/RELEASING.md)。

## 许可

源码许可由发布者决定。**SHARP 衍生权重不适用此源码许可**。权重属于 SHARP 的修改版，受 [Apple Machine Learning Research Model License](https://github.com/apple-aiml-research/ml-sharp/blob/main/LICENSE_MODEL) 约束，仅限非商业研究。

Apple Machine Learning Research Model is licensed under the Apple Machine Learning Research Model License Agreement.
