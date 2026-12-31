# Identity 目录说明

本目录用于放置**你自己合法持有的 Apple MFi 配件身份材料**，仓库不包含以下任何文件：

- `certificate.p7b`
- `leaf.cer`
- `private.x963`

这三个文件已写入 `.gitignore`，请勿提交到公开仓库。构建前把自备文件放入本目录即可（`project.yml` 会把整个目录作为资源打进 App 的 `Identity/`）。

构建打包脚本 `ci/package.sh` 会检查生成的 `.app` 中是否包含上述三个文件，缺失时会报错退出。
