package main

/*
#include <stdlib.h>
*/
import "C"

import (
	"context"
	"encoding/json"
	"fmt"
	"net"
	"os"
	"strconv"
	"strings"
	"sync"
	"time"
	"unsafe"

	"github.com/metacubex/mihomo/adapter"
	"github.com/metacubex/mihomo/common/convert"
	"github.com/metacubex/mihomo/component/process"
	"github.com/metacubex/mihomo/config"
	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/hub/executor"
	"github.com/metacubex/mihomo/log"
	"github.com/metacubex/mihomo/tunnel"
	_ "golang.org/x/crypto/x509roots/fallback"
)

var (
	coreMu      sync.Mutex
	activePort  int
	activeReady bool
)

type parsedNodeDTO struct {
	Name         string `json:"name"`
	Protocol     string `json:"protocol"`
	Host         string `json:"host"`
	Port         int    `json:"port"`
	RawProxyJSON string `json:"rawProxyJson"`
}

type parseRespDTO struct {
	Ok    bool            `json:"ok"`
	Nodes []parsedNodeDTO `json:"nodes"`
	Error string          `json:"error,omitempty"`
}

type startRespDTO struct {
	Ok       bool   `json:"ok"`
	Port     int    `json:"port"`
	Endpoint string `json:"endpoint"`
	Error    string `json:"error,omitempty"`
}

type urlTestRespDTO struct {
	Ok        bool   `json:"ok"`
	LatencyMs int    `json:"latencyMs"`
	Error     string `json:"error,omitempty"`
}

func toCJson(v any) *C.char {
	b, err := json.Marshal(v)
	if err != nil {
		return C.CString(`{"ok":false,"error":"marshal error"}`)
	}
	return C.CString(string(b))
}

func normalizeProtoName(t string) string {
	low := strings.ToLower(strings.TrimSpace(t))
	switch low {
	case "shadowsocks", "ss":
		return "ss"
	case "hysteria2", "hy2":
		return "hysteria2"
	case "socks5", "socks":
		return "socks5"
	case "http", "https", "vmess", "vless", "trojan":
		return low
	default:
		return "other"
	}
}

//export MihomoParseSubscription
func MihomoParseSubscription(rawTextC *C.char) *C.char {
	if rawTextC == nil {
		return toCJson(parseRespDTO{Ok: false, Error: "empty input"})
	}
	rawText := strings.TrimSpace(C.GoString(rawTextC))
	if len(rawText) == 0 {
		return toCJson(parseRespDTO{Ok: false, Error: "empty subscription content"})
	}

	var proxyMaps []map[string]any

	if rawCfg, err := config.UnmarshalRawConfig([]byte(rawText)); err == nil && rawCfg != nil && len(rawCfg.Proxy) > 0 {
		proxyMaps = rawCfg.Proxy
	} else if converted, errConv := convert.ConvertsV2Ray([]byte(rawText)); errConv == nil && len(converted) > 0 {
		proxyMaps = converted
	}

	if len(proxyMaps) == 0 {
		return toCJson(parseRespDTO{Ok: false, Error: "未识别到有效的 Clash YAML 或 V2Ray/VLESS/Hysteria2 节点"})
	}

	nodes := make([]parsedNodeDTO, 0, len(proxyMaps))
	for i, pm := range proxyMaps {
		if pm == nil {
			continue
		}
		if _, hasName := pm["name"]; !hasName {
			pm["name"] = fmt.Sprintf("Node-%d", i+1)
		}
		p, err := adapter.ParseProxy(pm)
		if err != nil || p == nil {
			continue
		}
		host, portStr, splitErr := net.SplitHostPort(p.Addr())
		portNum := 0
		if splitErr == nil {
			portNum, _ = strconv.Atoi(portStr)
		} else {
			if srv, ok := pm["server"]; ok {
				host = fmt.Sprintf("%v", srv)
			}
			if prt, ok := pm["port"]; ok {
				portNum, _ = strconv.Atoi(fmt.Sprintf("%v", prt))
			}
		}
		host = strings.Trim(host, "[]")
		rawBytes, errMarshal := json.Marshal(pm)
		if errMarshal != nil {
			continue
		}
		protoStr := ""
		if tp, ok := pm["type"]; ok {
			protoStr = normalizeProtoName(fmt.Sprintf("%v", tp))
		} else {
			protoStr = normalizeProtoName(p.Type().String())
		}
		nodes = append(nodes, parsedNodeDTO{
			Name:         p.Name(),
			Protocol:     protoStr,
			Host:         host,
			Port:         portNum,
			RawProxyJSON: string(rawBytes),
		})
	}

	if len(nodes) == 0 {
		return toCJson(parseRespDTO{Ok: false, Error: "订阅中的节点格式无法通过 Mihomo 校验"})
	}
	return toCJson(parseRespDTO{Ok: true, Nodes: nodes})
}

//export MihomoStartProxy
func MihomoStartProxy(homeDirC *C.char, mixedPort C.int, proxyJsonC *C.char) *C.char {
	coreMu.Lock()
	defer coreMu.Unlock()

	homeDir := "/data/storage/el2/base/haps/entry/files/mihomo"
	if homeDirC != nil {
		hd := strings.TrimSpace(C.GoString(homeDirC))
		if len(hd) > 0 {
			homeDir = hd
		}
	}
	_ = os.MkdirAll(homeDir, 0755)
	constant.SetHomeDir(homeDir)
	log.SetLevel(log.WARNING)

	port := int(mixedPort)
	if port <= 0 || port > 65535 {
		port = 17890
	}

	if proxyJsonC == nil {
		return toCJson(startRespDTO{Ok: false, Error: "missing proxy node definition"})
	}
	var proxyMap map[string]any
	if err := json.Unmarshal([]byte(C.GoString(proxyJsonC)), &proxyMap); err != nil || len(proxyMap) == 0 {
		return toCJson(startRespDTO{Ok: false, Error: fmt.Sprintf("invalid proxy json: %v", err)})
	}

	if _, hasUDP := proxyMap["udp"]; !hasUDP {
		proxyMap["udp"] = true
	}
	nodeName := fmt.Sprintf("%v", proxyMap["name"])
	if len(strings.TrimSpace(nodeName)) == 0 {
		nodeName = "XHarmonyProxyNode"
		proxyMap["name"] = nodeName
	}

	// Validate node with Mihomo adapter before applying
	if _, err := adapter.ParseProxy(proxyMap); err != nil {
		return toCJson(startRespDTO{Ok: false, Error: fmt.Sprintf("节点配置无效: %v", err)})
	}

	rawCfg := config.DefaultRawConfig()
	rawCfg.Port = 0
	rawCfg.SocksPort = 0
	rawCfg.RedirPort = 0
	rawCfg.TProxyPort = 0
	rawCfg.MixedPort = port
	rawCfg.BindAddress = "127.0.0.1"
	rawCfg.AllowLan = false
	rawCfg.Mode = tunnel.Rule
	rawCfg.IPv6 = false
	rawCfg.LogLevel = log.WARNING
	rawCfg.GeodataMode = false
	rawCfg.GeoAutoUpdate = false
	rawCfg.TCPConcurrent = true
	rawCfg.FindProcessMode = process.FindProcessOff
	rawCfg.Profile = config.RawProfile{
		StoreSelected: false,
		StoreFakeIP:   false,
	}
	rawCfg.Experimental = config.RawExperimental{
		QUICGoDisableGSO: true,
		QUICGoDisableECN: true,
	}
	rawCfg.DNS.Enable = true
	rawCfg.DNS.IPv6 = false
	rawCfg.DNS.DefaultNameserver = []string{"223.5.5.5", "119.29.29.29"}
	rawCfg.DNS.NameServer = []string{"223.5.5.5", "119.29.29.29", "8.8.8.8"}
	rawCfg.Proxy = []map[string]any{proxyMap}
	rawCfg.ProxyGroup = []map[string]any{
		{
			"name":    "XHARMONY_OUT",
			"type":    "select",
			"proxies": []string{nodeName},
		},
	}
	rawCfg.Rule = []string{"MATCH,XHARMONY_OUT"}

	parsedCfg, err := config.ParseRawConfig(rawCfg)
	if err != nil {
		return toCJson(startRespDTO{Ok: false, Error: fmt.Sprintf("内核配置解析失败: %v", err)})
	}

	executor.ApplyConfig(parsedCfg, true)

	addr := fmt.Sprintf("127.0.0.1:%d", port)
	listening := false
	for i := 0; i < 25; i++ {
		conn, dialErr := net.DialTimeout("tcp", addr, 80*time.Millisecond)
		if dialErr == nil {
			_ = conn.Close()
			listening = true
			break
		}
		time.Sleep(25 * time.Millisecond)
	}

	if !listening {
		return toCJson(startRespDTO{Ok: false, Error: fmt.Sprintf("本地端口 %s 启动监听失败", addr)})
	}

	activePort = port
	activeReady = true
	return toCJson(startRespDTO{
		Ok:       true,
		Port:     port,
		Endpoint: fmt.Sprintf("http://127.0.0.1:%d", port),
	})
}

//export MihomoStopProxy
func MihomoStopProxy() *C.char {
	coreMu.Lock()
	defer coreMu.Unlock()

	rawCfg := config.DefaultRawConfig()
	rawCfg.Port = 0
	rawCfg.SocksPort = 0
	rawCfg.MixedPort = 0
	rawCfg.AllowLan = false
	rawCfg.IPv6 = false
	rawCfg.LogLevel = log.SILENT
	rawCfg.GeodataMode = false
	rawCfg.GeoAutoUpdate = false
	rawCfg.FindProcessMode = process.FindProcessOff
	rawCfg.Profile = config.RawProfile{
		StoreSelected: false,
		StoreFakeIP:   false,
	}
	rawCfg.Rule = []string{"MATCH,DIRECT"}

	if parsedCfg, err := config.ParseRawConfig(rawCfg); err == nil {
		executor.ApplyConfig(parsedCfg, true)
	}
	activeReady = false
	activePort = 0
	return C.CString(`{"ok":true}`)
}

//export MihomoUrlTest
func MihomoUrlTest(testUrlC *C.char, timeoutMs C.int) *C.char {
	testUrl := "https://x.com/robots.txt"
	if testUrlC != nil {
		u := strings.TrimSpace(C.GoString(testUrlC))
		if len(u) > 0 {
			testUrl = u
		}
	}
	toMs := int(timeoutMs)
	if toMs <= 0 {
		toMs = 8000
	}

	proxies := tunnel.Proxies()
	target, ok := proxies["XHARMONY_OUT"]
	if !ok || target == nil {
		return toCJson(urlTestRespDTO{Ok: false, LatencyMs: -1, Error: "内置 Mihomo 核心尚未挂载代理节点"})
	}

	ctx, cancel := context.WithTimeout(context.Background(), time.Duration(toMs)*time.Millisecond)
	defer cancel()

	delay, err := target.URLTest(ctx, testUrl, nil)
	if err != nil {
		return toCJson(urlTestRespDTO{Ok: false, LatencyMs: -1, Error: err.Error()})
	}
	return toCJson(urlTestRespDTO{Ok: true, LatencyMs: int(delay)})
}

//export MihomoTestSingleProxy
func MihomoTestSingleProxy(proxyJsonC *C.char, testUrlC *C.char, timeoutMs C.int) *C.char {
	if proxyJsonC == nil {
		return toCJson(urlTestRespDTO{Ok: false, LatencyMs: -1, Error: "empty proxy json"})
	}
	var proxyMap map[string]any
	if err := json.Unmarshal([]byte(C.GoString(proxyJsonC)), &proxyMap); err != nil || len(proxyMap) == 0 {
		return toCJson(urlTestRespDTO{Ok: false, LatencyMs: -1, Error: "invalid proxy json"})
	}
	if _, hasUDP := proxyMap["udp"]; !hasUDP {
		proxyMap["udp"] = true
	}
	p, err := adapter.ParseProxy(proxyMap)
	if err != nil || p == nil {
		return toCJson(urlTestRespDTO{Ok: false, LatencyMs: -1, Error: fmt.Sprintf("%v", err)})
	}
	testUrl := "https://x.com/robots.txt"
	if testUrlC != nil {
		u := strings.TrimSpace(C.GoString(testUrlC))
		if len(u) > 0 {
			testUrl = u
		}
	}
	toMs := int(timeoutMs)
	if toMs <= 0 {
		toMs = 6000
	}
	ctx, cancel := context.WithTimeout(context.Background(), time.Duration(toMs)*time.Millisecond)
	defer cancel()

	delay, testErr := p.URLTest(ctx, testUrl, nil)
	if testErr != nil {
		return toCJson(urlTestRespDTO{Ok: false, LatencyMs: -1, Error: testErr.Error()})
	}
	return toCJson(urlTestRespDTO{Ok: true, LatencyMs: int(delay)})
}

//export MihomoIsRunning
func MihomoIsRunning() C.int {
	coreMu.Lock()
	defer coreMu.Unlock()
	if activeReady && activePort > 0 {
		return C.int(activePort)
	}
	return C.int(0)
}

//export MihomoFreeString
func MihomoFreeString(ptr *C.char) {
	if ptr != nil {
		C.free(unsafe.Pointer(ptr))
	}
}

func main() {}
