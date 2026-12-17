# 甲骨文云抢 ARM 傻瓜版

自动查找参数、循环抢甲骨文云 Always Free ARM 实例（VM.Standard.A1.Flex，默认 1 核 6GB）。不用手填 compartment-id、子网、镜像这些参数，脚本自己查。

## 前提

1. 有甲骨文云账号（Always Free 或付费均可）。
2. 装好 OCI CLI 并配好登录，`~/.oci/config` 存在且能用：
   - 安装：https://docs.oracle.com/en-us/iaas/Content/API/SDKDocs/cliinstall.htm
   - 配置：跑 `oci setup config`，按提示填 tenancy OCID、user OCID、区域，并把生成的公钥加到甲骨文控制台的用户 API Keys 里。
   - 验证：`oci iam region list` 能出结果就是配好了。
3. 本机有 SSH 公钥（`~/.ssh/id_ed25519.pub` 或 `id_rsa.pub`），没有就先跑 `ssh-keygen -t ed25519` 生成。

## 使用

```bash
chmod +x oci-grab.sh
./oci-grab.sh
```

脚本会自动：

- 从 `~/.oci/config` 读 tenancy OCID 当 compartment 用
- 查可用域（AD）、第一个子网、A1 形状的最新 Ubuntu 镜像
- 循环调用 `oci compute instance launch` 抢 1 核 6GB
- 没容量（Out of host capacity）等 85 秒重试；被限流（429）等 5 分钟重试；参数/权限错误直接停并打印原因
- 抢到后打印实例信息并退出，去控制台看公网 IP，用 SSH 私钥登录

## 常见问题

- **提示没有子网**：账号里还没建 VCN。去控制台 Networking → Virtual Cloud Networks → Start VCN Wizard，按向导建一个（选带公网子网的），再跑脚本。
- **一直没容量**：热门区域就是难抢，挂着慢慢等，或者把脚本开头的 `MEM=6` 改成 `MEM=1` 先抢 1 核 1GB 占位，抢到后在控制台把内存改大（实例运行中可改）。
- **想改规格/实例名**：改脚本开头 `OCPU`、`MEM`、`NAME` 三个变量。免费额度总量 2 核 12GB（以甲骨文当前政策为准），别超。
- **抢到了但连不上**：检查子网安全列表是否放行 22 端口入站。

## 说明

- 只调用甲骨文官方 OCI CLI，不涉及任何第三方服务；你的密钥只在本机，不经过任何人。
- 抢机频率已做限流退避，别把间隔改太短，容易触发 API 限流甚至账号风控。
