#!/bin/bash
# 甲骨文云抢 ARM 傻瓜版：装好 OCI CLI 并配好 ~/.oci/config 后直接跑
# 参数全自动查，不用手填。抢不到可把 OCPU/MEM 改成 1/1 先占位，抢到后控制台改大
OCPU=1; MEM=6   # 规格：1核6G（免费额度内，可改）
NAME=arm-free   # 实例名，可改

# 1. tenancy OCID 从 config 读（当 compartment 用）
TENANCY=$(grep -m1 '^tenancy=' ~/.oci/config | cut -d= -f2)
[ -z "$TENANCY" ] && { echo "没读到 tenancy，先配好 ~/.oci/config"; exit 1; }

# 2. 可用域 AD
AD=$(oci iam availability-domain list --compartment-id "$TENANCY" \
  --query 'data[0].name' --raw-output)
echo "AD: $AD"

# 3. 子网：取第一个；没有就去控制台建 VCN
SUBNET=$(oci network subnet list --compartment-id "$TENANCY" --all \
  --query 'data[0].id' --raw-output)
if [ -z "$SUBNET" ] || [ "$SUBNET" = "null" ]; then
  echo "没有子网：去控制台 Networking → Virtual Cloud Networks → Start VCN Wizard 建一个再跑"
  exit 1
fi
echo "子网: $SUBNET"

# 4. 镜像：A1 形状最新 Ubuntu
IMAGE=$(oci compute image list --compartment-id "$TENANCY" \
  --shape VM.Standard.A1.Flex --operating-system "Canonical Ubuntu" \
  --sort-by TIMECREATED --sort-order DESC \
  --query 'data[0].id' --raw-output)
[ -z "$IMAGE" ] || [ "$IMAGE" = "null" ] && { echo "没找到 Ubuntu 镜像"; exit 1; }
echo "镜像: $IMAGE"

# 5. SSH 公钥
KEY=~/.ssh/id_ed25519.pub; [ -f "$KEY" ] || KEY=~/.ssh/id_rsa.pub
[ -f "$KEY" ] || { echo "没有 SSH 公钥，先跑 ssh-keygen -t ed25519 生成"; exit 1; }

# 6. 循环抢
echo "开始抢 ${OCPU}C${MEM}G，Ctrl+C 停止"
while true; do
  OUT=$(oci compute instance launch --compartment-id "$TENANCY" \
    --availability-domain "$AD" --shape VM.Standard.A1.Flex \
    --shape-config "{\"ocpus\":$OCPU,\"memoryInGBs\":$MEM}" \
    --subnet-id "$SUBNET" --image-id "$IMAGE" \
    --assign-public-ip true --ssh-authorized-keys-file "$KEY" \
    --display-name "$NAME" 2>&1)
  if echo "$OUT" | grep -q '"lifecycle-state"'; then
    echo "抢到了！实例信息："; echo "$OUT"; exit 0
  elif echo "$OUT" | grep -qi "Out of host capacity"; then
    echo "$(date '+%H:%M:%S') 没容量，85秒后重试"; sleep 85
  elif echo "$OUT" | grep -qiE "429|TooManyRequests"; then
    echo "$(date '+%H:%M:%S') 被限流，5分钟后重试"; sleep 300
  elif echo "$OUT" | grep -qiE "NotAuthorized|InvalidParameter|NotAuthenticated"; then
    echo "参数/权限错误，停："; echo "$OUT"; exit 1
  else
    echo "$(date '+%H:%M:%S') 其他错误，85秒后重试："; echo "$OUT" | head -5; sleep 85
  fi
done
