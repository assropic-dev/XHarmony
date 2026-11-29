export interface XProxyCoreModule {
  parseSubscription: (rawText: string) => string;
  startProxy: (homeDir: string, mixedPort: number, proxyJson: string) => Promise<string>;
  stopProxy: () => Promise<string>;
  urlTest: (url: string, timeoutMs: number) => Promise<string>;
  testSingleProxy: (proxyJson: string, url: string, timeoutMs: number) => Promise<string>;
  isRunning: () => number;
}

declare const xproxyCore: XProxyCoreModule;
export default xproxyCore;
