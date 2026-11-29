const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
function compiler() {
  try {
    return require('typescript');
  } catch {
    if (!process.env.DEVECO_HOME) throw new Error('请设置 DEVECO_HOME 或安装 TypeScript。');
    return require(
      path.join(process.env.DEVECO_HOME, 'tools/hvigor/hvigor/node_modules/typescript'),
    );
  }
}
const ts = compiler();
const src = path.join(__dirname, '../entry/src/main/ets/services');
const redirect = 'https://qa.example.invalid/xharmony/oauth/callback';
const native = 'com.xharmony.opensource://oauth/callback';
class HarmonyURL extends URL {
  get params() {
    return this.searchParams;
  }
}
const asString = (b) => Buffer.from(b || []).toString('utf8');
const successful = (access = 'fixture-access', refresh = 'fixture-refresh') => ({
  status: 200,
  body: {
    token_type: 'bearer',
    access_token: access,
    refresh_token: refresh,
    scope: 'tweet.read users.read offline.access',
    expires_in: 7200,
  },
});
const tick = () => new Promise((resolve) => setImmediate(resolve));
function fixture() {
  const assets = new Map(),
    browser = [],
    requests = [],
    app = new Map(),
    compiled = new Map();
  let id = '',
    configuredRedirect = redirect,
    failAlias = '';
  let respond = () => successful();
  const Tag = Object.fromEntries(
    [
      'ALIAS',
      'SECRET',
      'RETURN_TYPE',
      'SYNC_TYPE',
      'CONFLICT_RESOLUTION',
      'ACCESSIBILITY',
      'DATA_LABEL_CRITICAL_1',
    ].map((k) => [k, k]),
  );
  const asset = {
    Tag,
    ErrorCode: { NOT_FOUND: 24000002 },
    ReturnType: { ALL: 0, ATTRIBUTES: 1 },
    Accessibility: { DEVICE_UNLOCKED: 2 },
    SyncType: { NEVER: 0 },
    ConflictResolution: { OVERWRITE: 0 },
    querySync(q) {
      const v = assets.get(asString(q.get(Tag.ALIAS)));
      if (!v) throw { code: 24000002 };
      return [v];
    },
    addSync(a) {
      const name = asString(a.get(Tag.ALIAS));
      assert.ok(a.get(Tag.SECRET).length <= 1024);
      assert.equal(a.get(Tag.ACCESSIBILITY), 2);
      assert.equal(a.get(Tag.SYNC_TYPE), 0);
      if (name === failAlias) throw { code: 9 };
      assets.set(name, new Map(a));
    },
    removeSync(q) {
      if (!q.get(Tag.ALIAS)) throw { code: 401 };
      if (!assets.delete(asString(q.get(Tag.ALIAS)))) throw { code: 24000002 };
    },
  };
  class RcpRequest {
    constructor(url, method, headers, body) {
      Object.assign(this, { url, method, headers, body });
    }
  }
  const kit = {
    '@kit.ArkTS': {
      url: { URL: HarmonyURL },
      util: {
        TextEncoder: { create: () => ({ encodeInto: (s) => Buffer.from(s) }) },
        TextDecoder: { create: () => ({ decodeToString: asString }) },
        Base64Helper: class {
          encodeToStringSync(b) {
            return Buffer.from(b).toString('base64');
          }
        },
      },
    },
    '@kit.AssetStoreKit': { asset },
    '@kit.BasicServicesKit': {},
    '@kit.AbilityKit': {},
    '@kit.CryptoArchitectureKit': {
      cryptoFramework: {
        createRandom: () => ({ generateRandomSync: (n) => ({ data: crypto.randomBytes(n) }) }),
        createMd: () => {
          const h = crypto.createHash('sha256');
          return { updateSync: (x) => h.update(x.data), digestSync: () => ({ data: h.digest() }) };
        },
      },
    },
    '@kit.RemoteCommunicationKit': {
      rcp: {
        Request: RcpRequest,
        createSession: () => ({
          async fetch(req) {
            requests.push(req);
            const answer = await respond(req);
            return { statusCode: answer.status, toString: () => JSON.stringify(answer.body) };
          },
          close() {},
        }),
      },
    },
    './XPrefsService': {
      xPrefs: {
        getOAuthRegistration: () => ({ clientId: id, redirectUri: configuredRedirect }),
        setOAuthRegistration: (value) => {
          id = value.clientId;
          configuredRedirect = value.redirectUri;
        },
      },
    },
    './XProxyService': {
      xProxy: {
        getConfig: () => ({ enabled: true }),
        getNativeHttpProxyAsync: async () => ({ host: '127.0.0.1', port: 17890 }),
        getStatus: () => ({ effectiveEndpoint: 'http://127.0.0.1:17890' }),
        getActiveAuthCredentials: () => undefined,
      },
    },
  };
  function load(name) {
    if (kit[name]) return kit[name];
    if (compiled.has(name)) return compiled.get(name);
    const esm = fs.readFileSync(path.join(src, path.basename(name) + '.ets'), 'utf8');
    const js = ts.transpileModule(esm, {
      compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021 },
    }).outputText;
    const exports = {};
    vm.runInNewContext(js, {
      exports,
      require: load,
      canIUse: () => true,
      AppStorage: { setOrCreate: (k, v) => app.set(k, v) },
      Uint8Array,
      Date,
      Error,
    });
    compiled.set(name, exports);
    return exports;
  }
  const { XOAuthService, pkceChallenge } = load('./XOAuthService');
  const { XOAuthVault } = load('./XOAuthVault');
  const service = new XOAuthService();
  const ctx = {
    startAbility: async (want) => browser.push(want.uri),
    openLink: async () => assert.fail('unexpected fallback'),
  };
  async function start(s = service) {
    await s.begin(ctx, 'fixture-public-client');
    return new URL(browser.at(-1));
  }
  function comeback(s, authorize, code = 'fixture-code') {
    s.receiveCallback(
      native +
        '?state=' +
        encodeURIComponent(authorize.searchParams.get('state')) +
        '&code=' +
        encodeURIComponent(code),
    );
  }
  return {
    service,
    XOAuthService,
    XOAuthVault,
    pkceChallenge,
    assets,
    app,
    requests,
    browser,
    ctx,
    start,
    comeback,
    respond: (fn) => {
      respond = fn;
    },
    fail: (v) => {
      failAlias = v;
    },
    publicId: () => id,
  };
}
test('PKCE S256 使用 RFC 7636 测试向量', () => {
  const f = fixture();
  assert.equal(
    f.pkceChallenge('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'),
    'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
  );
});
test('安全存储的长记录跨块完整，写中断保留旧记录，退出清理两槽', () => {
  const f = fixture(),
    v = new f.XOAuthVault(),
    old = '字符'.repeat(900),
    next = '下一次'.repeat(600);
  v.write('session', old);
  assert.equal(v.read('session'), old);
  f.fail('xharmony.oauth2.v1.session.b.1');
  assert.throws(() => v.write('session', next));
  assert.equal(v.read('session'), old);
  f.fail('');
  v.write('session', next);
  assert.equal(v.read('session'), next);
  v.remove('session');
  assert.equal(v.read('session'), undefined);
  assert.equal(f.assets.size, 0);
});
test('发起授权只用浏览器与公开 Client ID，挑战和授权范围正确', async () => {
  const f = fixture(),
    u = await f.start(),
    grant = JSON.parse(new f.XOAuthVault().read('authorization'));
  assert.equal(u.origin, 'https://x.com');
  assert.equal(u.pathname, '/i/oauth2/authorize');
  assert.equal(u.searchParams.get('redirect_uri'), redirect);
  assert.equal(u.searchParams.get('code_challenge_method'), 'S256');
  assert.deepEqual(u.searchParams.get('scope').split(' '), [
    'tweet.read',
    'users.read',
    'offline.access',
  ]);
  assert.equal(u.searchParams.get('code_challenge'), f.pkceChallenge(grant.verifier));
  assert.ok(grant.verifier.length >= 43);
  assert.ok(grant.state.length >= 43);
  assert.ok(!u.href.includes(grant.verifier));
  assert.equal(f.publicId(), 'fixture-public-client');
});
test('不匹配、重复字段和非预期回调不换取令牌；一次有效回调只交换一次', async () => {
  const f = fixture(),
    u = await f.start(),
    state = u.searchParams.get('state');
  assert.equal(f.service.receiveCallback('xharmony://home'), false);
  for (const cb of [
    native + '?code=z&state=other',
    native + '?code=z&state=' + state + '&state=' + state,
    native + '?state=' + state + '&code=z&code=z',
    native.replace('/callback', '/other') + '?state=' + state + '&code=z',
  ])
    f.service.receiveCallback(cb);
  assert.equal(f.requests.length, 0);
  f.comeback(f.service, u);
  f.comeback(f.service, u);
  await tick();
  assert.equal(f.requests.length, 1);
  assert.equal(f.service.phase, 'authorized');
  const q = new URLSearchParams(f.requests[0].body);
  assert.equal(q.get('redirect_uri'), redirect);
  assert.equal(q.get('grant_type'), 'authorization_code');
  assert.equal(q.has('client_secret'), false);
  assert.equal(f.requests[0].configuration.transfer.autoRedirect, false);
  assert.equal(f.requests[0].configuration.proxy.url, 'http://127.0.0.1:17890');
  assert.equal(new f.XOAuthVault().read('authorization'), undefined);
  assert.equal(typeof f.app.get('xOAuthRevision'), 'number');
});
test('进程冷启动可以接回待授权请求；重复交付不破坏当前会话', async () => {
  const f = fixture(),
    u = await f.start(),
    cold = new f.XOAuthService();
  f.comeback(cold, u);
  assert.equal(f.requests.length, 0);
  cold.initialize();
  await tick();
  assert.equal(cold.hasSession(), true);
  f.comeback(cold, u);
  await tick();
  assert.equal(f.requests.length, 1);
  cold.rememberViewer({ id: '42', name: '示例账号' }, cold.sessionVersion);
  const restart = new f.XOAuthService();
  restart.initialize();
  assert.equal(restart.cachedViewer().id, '42');
});
test('取消、过期授权码和用户拒绝都不会建立账号', async () => {
  const f = fixture(),
    u = await f.start(),
    state = u.searchParams.get('state');
  f.service.receiveCallback(native + '?state=' + state + '&error=access_denied');
  assert.equal(f.service.hasSession(), false);
  assert.equal(f.requests.length, 0);
  const v = new f.XOAuthVault(),
    u2 = await f.start();
  const pending = JSON.parse(v.read('authorization'));
  pending.code = 'fixture';
  pending.receivedAt = Date.now() - 35000;
  v.write('authorization', JSON.stringify(pending));
  const cold = new f.XOAuthService();
  cold.initialize();
  await tick();
  assert.equal(f.requests.length, 0);
  assert.equal(v.read('authorization'), undefined);
  f.service.cancelPending();
  f.comeback(f.service, u2);
  await tick();
  assert.equal(f.service.hasSession(), false);
});
test('并发的 401 只更新一次令牌，旧请求不能落到新账号', async () => {
  const f = fixture(),
    u = await f.start();
  f.comeback(f.service, u);
  await tick();
  let total = 0,
    readStarted;
  const entered = new Promise((r) => (readStarted = r));
  let release;
  f.respond(async (req) => {
    if (req.method === 'POST') {
      total++;
      await new Promise((r) => setTimeout(r, 4));
      return successful('replacement-access', 'replacement-refresh');
    }
    if (req.headers.authorization === 'Bearer fixture-access') return { status: 401, body: {} };
    return { status: 200, body: { data: { id: '42' } } };
  });
  await Promise.all([f.service.getApiJson('/2/users/me'), f.service.getApiJson('/2/users/me')]);
  assert.equal(total, 1);
  f.respond(async (req) => {
    if (req.url.endsWith('/revoke')) return { status: 200, body: {} };
    readStarted();
    return new Promise((resolve) => (release = resolve));
  });
  const waiting = f.service.getApiJson('/2/users/me');
  await entered;
  await f.service.signOut();
  release({ status: 200, body: { data: { id: '42' } } });
  await assert.rejects(waiting, /账号已更改/);
  assert.equal(f.service.hasSession(), false);
});
test('公开 API 的错误状态和限制准确传达，拒绝非授权读路径', async () => {
  const f = fixture(),
    u = await f.start();
  f.comeback(f.service, u);
  await tick();
  for (const status of [402, 403, 429, 502]) {
    f.respond(() => ({ status, body: {} }));
    await assert.rejects(f.service.getApiJson('/2/users/me'), new RegExp(String(status)));
  }
  await assert.rejects(f.service.getApiJson('/other'), /范围/);
});
