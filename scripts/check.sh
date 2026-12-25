#!/bin/bash
# 类型检查两个 App，再并行跑全部测试。产物放进被忽略的 build/，不启动 App、不改系统设置。
set -u
cd "$(dirname "$0")/.." || exit 1
mkdir -p build
swift=(xcrun swiftc -swift-version 5 -parse-as-library)
header=(-import-objc-header Sender/Sources/CGVirtualDisplay-Bridging.h)
sender=(); for f in Sender/Sources/*.swift; do [[ $f == */AppDelegate.swift ]] || sender+=("$f"); done
shared=(); for f in Shared/*.swift; do [[ $f == */Log.swift ]] || shared+=("$f"); done
ui=(Sender/Sources/{RecoveryPolicy,ControlPanel,FirstClickView,TestPattern}.swift Shared/Log.swift)

# 换掉监听网卡的入口只能存在于测试编译里
if grep -rn LISTENER_SCOPE_TESTS project.yml Config; then
  echo "失败：LISTENER_SCOPE_TESTS 只能由本脚本定义，App 工程里定义它会让监听范围能被替换"; exit 1
fi
# 监听口只能有 StreamServer 里那一个，新增的不会被下面的测试覆盖
if grep -rnE 'NWListener\(|SOCK_(STREAM|DGRAM)' Sender Receiver Shared --include='*.swift' | grep -v 'Sender/Sources/StreamServer.swift:.*requiredInterface'; then
  echo "失败：上面这行新开了网络入口。监听只放在 StreamServer，并用 AirNet.tcpParameters(requiredInterface:) 限定雷雳网桥"; exit 1
fi

run_test() {   # 名字 源文件...
  local name=$1; shift
  "${swift[@]}" "$@" -o "build/$name" && "build/$name"
}
names=() pids=()
start() { local name=$1; shift; names+=("$name"); "$@" > "build/check-$name.log" 2>&1 & pids+=($!); }
start sender-types "${swift[@]}" -typecheck "${header[@]}" Sender/Sources/*.swift Shared/*.swift
start receiver-types "${swift[@]}" -typecheck Receiver/Sources/*.swift Shared/*.swift
start recovery run_test recovery-tests Sender/Sources/RecoveryPolicy.swift Tests/RecoveryTests.swift
start control-panel run_test control-panel-tests "${ui[@]}" Tests/ControlPanelTests.swift
start overlay run_test overlay-tests "${header[@]}" "${sender[@]}" Shared/*.swift Receiver/Sources/OverlayDisplay.swift Tests/OverlayTests.swift
start raw-frame run_test raw-tests "${header[@]}" "${sender[@]}" Shared/*.swift Tests/RawFrameTests.swift
start listener-scope run_test listener-scope-tests -D LISTENER_SCOPE_TESTS "${header[@]}" "${sender[@]}" "${shared[@]}" Receiver/Sources/StreamClient.swift Tests/ListenerScopeTests.swift

failed=0
for i in "${!names[@]}"; do
  if wait "${pids[$i]}"; then
    echo "通过 ${names[$i]}：$(tail -n 1 "build/check-${names[$i]}.log")"
    grep '^跳过' "build/check-${names[$i]}.log"
  else failed=1; echo "失败 ${names[$i]}："; grep -vE 'warning:' "build/check-${names[$i]}.log" | tail -n 30; fi
done
exit $failed
