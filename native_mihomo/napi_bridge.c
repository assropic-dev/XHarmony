#include "napi/native_api.h"
#include <hilog/log.h>
#include <stdlib.h>
#include <string.h>

extern char* MihomoParseSubscription(char* rawTextC);
extern char* MihomoStartProxy(char* homeDirC, int mixedPort, char* proxyJsonC);
extern char* MihomoStopProxy(void);
extern char* MihomoUrlTest(char* testUrlC, int timeoutMs);
extern char* MihomoTestSingleProxy(char* proxyJsonC, char* testUrlC, int timeoutMs);
extern int MihomoIsRunning(void);
extern void MihomoFreeString(char* ptr);

static char* DupNapiUtf8(napi_env env, napi_value val) {
    size_t len = 0;
    if (napi_get_value_string_utf8(env, val, NULL, 0, &len) != napi_ok) {
        char* empty = (char*)malloc(1);
        if (empty) empty[0] = '\0';
        return empty;
    }
    char* buf = (char*)malloc(len + 1);
    if (!buf) return NULL;
    napi_get_value_string_utf8(env, val, buf, len + 1, &len);
    buf[len] = '\0';
    return buf;
}

typedef struct {
    napi_async_work work;
    napi_deferred deferred;
    char* homeDir;
    int32_t mixedPort;
    char* proxyJson;
    char* resultJson;
} StartWorkCtx;

typedef struct {
    napi_async_work work;
    napi_deferred deferred;
    char* resultJson;
} StopWorkCtx;

typedef struct {
    napi_async_work work;
    napi_deferred deferred;
    char* url;
    int32_t timeoutMs;
    char* resultJson;
} UrlTestWorkCtx;

static napi_value ParseSubscriptionFn(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1] = {NULL};
    napi_get_cb_info(env, info, &argc, args, NULL, NULL);
    char* rawText = argc >= 1 ? DupNapiUtf8(env, args[0]) : NULL;
    char* cRes = MihomoParseSubscription(rawText ? rawText : (char*)"");
    if (rawText) free(rawText);

    const char* outStr = cRes ? cRes : "{\"ok\":false,\"error\":\"null parse result\"}";
    napi_value result = NULL;
    napi_create_string_utf8(env, outStr, strlen(outStr), &result);
    if (cRes) MihomoFreeString(cRes);
    return result;
}

static void ExecuteStartWork(napi_env env, void* data) {
    (void)env;
    StartWorkCtx* c = (StartWorkCtx*)data;
    c->resultJson = MihomoStartProxy(
        c->homeDir ? c->homeDir : (char*)"",
        (int)c->mixedPort,
        c->proxyJson ? c->proxyJson : (char*)""
    );
}

static void CompleteStartWork(napi_env env, napi_status status, void* data) {
    (void)status;
    StartWorkCtx* c = (StartWorkCtx*)data;
    const char* outStr = c->resultJson ? c->resultJson : "{\"ok\":false,\"error\":\"null start result\"}";
    napi_value out = NULL;
    napi_create_string_utf8(env, outStr, strlen(outStr), &out);
    napi_resolve_deferred(env, c->deferred, out);
    if (c->resultJson) MihomoFreeString(c->resultJson);
    if (c->homeDir) free(c->homeDir);
    if (c->proxyJson) free(c->proxyJson);
    napi_delete_async_work(env, c->work);
    free(c);
}

static napi_value StartProxyFn(napi_env env, napi_callback_info info) {
    size_t argc = 3;
    napi_value args[3] = {NULL, NULL, NULL};
    napi_get_cb_info(env, info, &argc, args, NULL, NULL);

    StartWorkCtx* c = (StartWorkCtx*)calloc(1, sizeof(StartWorkCtx));
    c->mixedPort = 17890;
    if (argc >= 1) c->homeDir = DupNapiUtf8(env, args[0]);
    if (argc >= 2) napi_get_value_int32(env, args[1], &c->mixedPort);
    if (argc >= 3) c->proxyJson = DupNapiUtf8(env, args[2]);

    napi_value promise = NULL;
    napi_create_promise(env, &c->deferred, &promise);
    napi_value resName = NULL;
    napi_create_string_utf8(env, "MihomoStartWork", NAPI_AUTO_LENGTH, &resName);
    napi_create_async_work(env, NULL, resName, ExecuteStartWork, CompleteStartWork, c, &c->work);
    napi_queue_async_work(env, c->work);
    return promise;
}

static void ExecuteStopWork(napi_env env, void* data) {
    (void)env;
    StopWorkCtx* c = (StopWorkCtx*)data;
    c->resultJson = MihomoStopProxy();
}

static void CompleteStopWork(napi_env env, napi_status status, void* data) {
    (void)status;
    StopWorkCtx* c = (StopWorkCtx*)data;
    const char* outStr = c->resultJson ? c->resultJson : "{\"ok\":true}";
    napi_value out = NULL;
    napi_create_string_utf8(env, outStr, strlen(outStr), &out);
    napi_resolve_deferred(env, c->deferred, out);
    if (c->resultJson) MihomoFreeString(c->resultJson);
    napi_delete_async_work(env, c->work);
    free(c);
}

static napi_value StopProxyFn(napi_env env, napi_callback_info info) {
    (void)info;
    StopWorkCtx* c = (StopWorkCtx*)calloc(1, sizeof(StopWorkCtx));
    napi_value promise = NULL;
    napi_create_promise(env, &c->deferred, &promise);
    napi_value resName = NULL;
    napi_create_string_utf8(env, "MihomoStopWork", NAPI_AUTO_LENGTH, &resName);
    napi_create_async_work(env, NULL, resName, ExecuteStopWork, CompleteStopWork, c, &c->work);
    napi_queue_async_work(env, c->work);
    return promise;
}

static void ExecuteUrlTestWork(napi_env env, void* data) {
    (void)env;
    UrlTestWorkCtx* c = (UrlTestWorkCtx*)data;
    c->resultJson = MihomoUrlTest(c->url ? c->url : (char*)"", (int)c->timeoutMs);
}

static void CompleteUrlTestWork(napi_env env, napi_status status, void* data) {
    (void)status;
    UrlTestWorkCtx* c = (UrlTestWorkCtx*)data;
    const char* outStr = c->resultJson ? c->resultJson : "{\"ok\":false,\"error\":\"null test\"}";
    napi_value out = NULL;
    napi_create_string_utf8(env, outStr, strlen(outStr), &out);
    napi_resolve_deferred(env, c->deferred, out);
    if (c->resultJson) MihomoFreeString(c->resultJson);
    if (c->url) free(c->url);
    napi_delete_async_work(env, c->work);
    free(c);
}

static napi_value UrlTestFn(napi_env env, napi_callback_info info) {
    size_t argc = 2;
    napi_value args[2] = {NULL, NULL};
    napi_get_cb_info(env, info, &argc, args, NULL, NULL);

    UrlTestWorkCtx* c = (UrlTestWorkCtx*)calloc(1, sizeof(UrlTestWorkCtx));
    c->timeoutMs = 8000;
    if (argc >= 1) c->url = DupNapiUtf8(env, args[0]);
    if (argc >= 2) napi_get_value_int32(env, args[1], &c->timeoutMs);

    napi_value promise = NULL;
    napi_create_promise(env, &c->deferred, &promise);
    napi_value resName = NULL;
    napi_create_string_utf8(env, "MihomoUrlTestWork", NAPI_AUTO_LENGTH, &resName);
    napi_create_async_work(env, NULL, resName, ExecuteUrlTestWork, CompleteUrlTestWork, c, &c->work);
    napi_queue_async_work(env, c->work);
    return promise;
}

typedef struct {
    napi_async_work work;
    napi_deferred deferred;
    char* proxyJson;
    char* url;
    int32_t timeoutMs;
    char* resultJson;
} SingleTestWorkCtx;

static void ExecuteSingleTestWork(napi_env env, void* data) {
    (void)env;
    SingleTestWorkCtx* c = (SingleTestWorkCtx*)data;
    c->resultJson = MihomoTestSingleProxy(
        c->proxyJson ? c->proxyJson : (char*)"",
        c->url ? c->url : (char*)"",
        (int)c->timeoutMs
    );
}

static void CompleteSingleTestWork(napi_env env, napi_status status, void* data) {
    (void)status;
    SingleTestWorkCtx* c = (SingleTestWorkCtx*)data;
    const char* outStr = c->resultJson ? c->resultJson : "{\"ok\":false,\"error\":\"null single test\"}";
    napi_value out = NULL;
    napi_create_string_utf8(env, outStr, strlen(outStr), &out);
    napi_resolve_deferred(env, c->deferred, out);
    if (c->resultJson) MihomoFreeString(c->resultJson);
    if (c->proxyJson) free(c->proxyJson);
    if (c->url) free(c->url);
    napi_delete_async_work(env, c->work);
    free(c);
}

static napi_value TestSingleProxyFn(napi_env env, napi_callback_info info) {
    size_t argc = 3;
    napi_value args[3] = {NULL, NULL, NULL};
    napi_get_cb_info(env, info, &argc, args, NULL, NULL);

    SingleTestWorkCtx* c = (SingleTestWorkCtx*)calloc(1, sizeof(SingleTestWorkCtx));
    c->timeoutMs = 6000;
    if (argc >= 1) c->proxyJson = DupNapiUtf8(env, args[0]);
    if (argc >= 2) c->url = DupNapiUtf8(env, args[1]);
    if (argc >= 3) napi_get_value_int32(env, args[2], &c->timeoutMs);

    napi_value promise = NULL;
    napi_create_promise(env, &c->deferred, &promise);
    napi_value resName = NULL;
    napi_create_string_utf8(env, "MihomoSingleTestWork", NAPI_AUTO_LENGTH, &resName);
    napi_create_async_work(env, NULL, resName, ExecuteSingleTestWork, CompleteSingleTestWork, c, &c->work);
    napi_queue_async_work(env, c->work);
    return promise;
}

static napi_value IsRunningFn(napi_env env, napi_callback_info info) {
    (void)info;
    int port = MihomoIsRunning();
    napi_value result = NULL;
    napi_create_int32(env, port, &result);
    return result;
}

static napi_value InitXProxyCore(napi_env env, napi_value exports) {
    napi_property_descriptor desc[] = {
        {"parseSubscription", NULL, ParseSubscriptionFn, NULL, NULL, NULL, napi_default, NULL},
        {"startProxy", NULL, StartProxyFn, NULL, NULL, NULL, napi_default, NULL},
        {"stopProxy", NULL, StopProxyFn, NULL, NULL, NULL, napi_default, NULL},
        {"urlTest", NULL, UrlTestFn, NULL, NULL, NULL, napi_default, NULL},
        {"testSingleProxy", NULL, TestSingleProxyFn, NULL, NULL, NULL, napi_default, NULL},
        {"isRunning", NULL, IsRunningFn, NULL, NULL, NULL, napi_default, NULL}
    };
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    OH_LOG_Print(LOG_APP, LOG_INFO, 0x0010, "XProxyCore", "Mihomo N-API module initialized");
    return exports;
}

static napi_module g_xproxyModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = NULL,
    .nm_register_func = InitXProxyCore,
    .nm_modname = "xproxycore",
    .nm_priv = NULL,
    .reserved = {0},
};

__attribute__((constructor)) static void RegisterXProxyCore(void) {
    napi_module_register(&g_xproxyModule);
}
