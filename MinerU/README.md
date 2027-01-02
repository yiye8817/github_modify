# MinerU 转换器更新脚本

适用于已合入桌面转换器和 Standard 在线 OCR 扩展的 MinerU 4.5.8 工作区。上游基线记录在 `base-revision`。公开目录只保存脚本、OCR 与视觉模型增量补丁和测试。完整基础补丁含服务地址，和接口配置、客户端密钥一样需要留在本机。

## 更新已有部署

在 `github_modify` 仓库根目录执行。将 `app` 换成实际部署目录。

```sh
app=/path/to/MinerU
./MinerU/update-api.sh "$app"
cd "$app"
./install-api.sh
.venv/bin/python check-ocr.py
```

- 脚本先检查目标目录、已有脚本和补丁。检测到已更新会跳过，补丁冲突或同名脚本内容不一致会停止。更新不执行 Git 提交、推送、依赖安装或服务重启。
- 更新保留私有配置、客户端密钥、模型和现有进程。旧部署请在本机核对地址查询服务的端口。地址查询、图片上传和 MinerU 监听分别配置。
- `check-ocr.py` 默认只读取配置。需要验证自研服务时执行 `.venv/bin/python check-ocr.py --probe`，会查询主备地址并上传一张合成测试图，检查识别文字和坐标。不会读取业务文档或调用百度和大模型。
- 确认原任务已结束且结果已下载后，再按原启动方式重启。需要先验证时，可在部署目录执行 `./run-api.sh --host 127.0.0.1 --port 18001`，检查通过后用 Ctrl+C 停止测试进程。

## 在新机器上安装

准备 Git、uv 和可信的私有轻量包。将轻量包解压到 Git 仓库以外的私有目录，保留原有的 `converter.patch` 和 `base-revision`。目标目录必须尚不存在。

```sh
kit=/path/to/MinerU-API-source-kit
app=/path/to/new/MinerU
./MinerU/clone-api.sh "$kit" "$app"
cd "$app"
./install-api.sh
./run-api.sh
```

克隆脚本按基线拉取上游代码，在本地 `converter-api` 分支依次应用私有基础补丁和公开增量。改动留在工作区，脚本不提交或推送。私有包中若有 `config/api.json`，只复制到新部署的 Git 忽略目录，权限为 600。没有在线配置时可以使用本地 Basic 或 Flash。请勿提交包含真实地址的基础补丁或解压后的目录。

`install-api.sh` 和 `run-api.sh` 是部署目录使用的启动文件，首次安装后在部署目录执行。默认准备 ONNX 和本地 VLM 所需的 GGUF 模型。兼容 `--with-gguf`，只使用 Basic 或 Flash 时可选 `--onnx-only`。

## 增量范围和回归

Standard 先用本地 VLM 处理版面中的视觉区域。模型载入或推理失败时，才将当前页待处理区域交给配置的在线视觉模型。空公式等局部问题只补识别对应裁片。日志中的 `online_regions` 记录实际在线补识别数。移除私有配置中的 `mimo` 节可禁用在线视觉补识别。

在线视觉请求串行执行，每个进程的请求起始时间至少间隔 1 秒。遇到 HTTP 429 和临时网关错误会遵守 `Retry-After`，按 2、4、8 秒退避，最多重试三次。等待超过 120 秒时报错，取消后停止提交裁片。

自研 OCR 不可用时，已配置的百度 OCR 补识别当前页。每份文档的百度请求间隔至少 0.55 秒。遇到限流错误 18 或暂时网络故障时，依次等待 1、2、4 秒，最多重试当前页三次。等待期间可取消。自研恢复后优先切回，避免重发已成功的页面。错误码 6 和 17 分别提示检查接口权限与当日额度。

在装好测试依赖的 MinerU 工作区，可用模拟响应验证限流、探测恢复和取消行为。

```sh
.venv/bin/python -m pytest -q -o addopts='' projects/converter_gui/test_ocr_fallback.py projects/converter_gui/test_vision.py
```

## 分别设置 OCR 和 VLM 设备

在本机 `config/api.json` 的顶层加入下列 `inference` 对象，保留现有的 `server` 和需要的服务配置。示例中 OCR 使用 CPU，VLM 使用支持 Vulkan 的 GPU。启动时读取这些设置。

```json
{
  "inference": {
    "ocr_backend": "local",
    "ocr_device": "cpu",
    "vlm_device": "gpu",
    "baidu_min_confidence": 0.78,
    "online_table_pixels": 1200000
  }
}
```

- `ocr_backend` 选择 `local` 时，Standard 的 auto 和 ocr 用本地 PP-OCRv6。可移除 `paddle` 配置。旧配置未指定此项时继续使用 `paddle` 和原有故障恢复机制。
- `ocr_device` 支持 `cpu`、`gpu`，同时决定默认 ONNX 小模型设备。独立 OCR 的表单参数只影响该次请求。VLM 可选 `cpu`、`gpu`、`auto`。默认 `auto` 沿用引擎既有选型。VLM 使用 GPU 需要 Vulkan 硬件驱动，Linux GPU OCR 使用 ONNX WebGPU。健康检查中的默认设备只反映小模型，需结合推理日志和显存确认 VLM。
- 配置 `baidu` 后，本地 OCR 异常时使用百度补页。开启置信度阈值后，有文字块但没有匹配结果，或检测到的文字行平均置信度低于阈值时，会发送当前页图片。保留百度未匹配的本地内容。在线补页失败且已有本地结果时保留原结果并记录失败。
- 配置 `mimo` 后，视觉识别失败时仅上传对应裁片。达到像素阈值的大表格直接走在线模型，遇到限流按原策略等待，重试失败后改用本地模型。含图片块的页面保留完整上下文，先用本地模型。阈值只是估计复杂度，网络较慢时可关闭主动分流。
- 两个阈值默认为 0，表示只在故障或结果不完整时补识别。要禁止任何文档上传，在本地模式下移除 `baidu` 和 `mimo` 两节。不会调用外部 OCR 工作台的加载或卸载接口。
- 桌面端可选择「Standard · 本地 OCR + 本地视觉」全程离线运行，或选择「纯 OCR · 本地 CPU / GPU」。原自研 OCR 选项仍按界面提示访问远程接口。

### 纯 OCR 接口

`POST /v1/ocr` 沿用 Bearer 鉴权，使用 multipart 表单字段 `file`、可选的 `device`（`cpu` 或 `gpu`）和 PDF 的 `page_range`。返回全文、每页文字、行坐标、置信度、实际执行提供程序和耗时。行框以该页渲染图片像素为单位。纯 OCR 无需视觉模型或在线凭据，GPU 会话不可用时返回错误。该同步接口适合图片或小范围选页，需保留表格与公式结构时使用 Standard。

```sh
.venv/bin/python -m projects.converter_gui.client sample.pdf --ocr-only cpu --pages 1-2
.venv/bin/python -m projects.converter_gui.client sample.png --ocr-only gpu
```

`run-api.sh` 在 Linux 上仅当部署目录的 `config/gpu-compat/<内核驱动版本>/` 已备有匹配的 NVIDIA 用户态库时才在本进程选用它们。系统驱动正常时无需此目录。请勿将私有配置或驱动库加入公开补丁。
