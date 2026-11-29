import {
  XDMConversation,
  XNotification,
  XTrendItem,
  XTweet,
  XUser
} from '../models/XModels';

export function buildPreviewUsers(): XUser[] {
  const me: XUser = {
    id: 'preview_me',
    name: 'Harmony 探索者',
    screenName: 'harmony_dev',
    avatarUrl: '',
    bannerUrl: '',
    bio: 'XHarmony 演示账号。',
    location: '中国 · 深圳',
    website: 'https://developer.huawei.com',
    joinedDate: '2026年11月加入',
    verified: true,
    verifiedType: 'blue',
    followersCount: 1280,
    followingCount: 186,
    postsCount: 42,
    isFollowing: false,
    isMe: true
  };

  const uHarmony: XUser = {
    id: 'u_harmony',
    name: 'Stage 开发笔记',
    screenName: 'stage_dev_notes',
    avatarUrl: '',
    bannerUrl: '',
    bio: 'ArkTS、ArkUI 与鸿蒙全场景生态技术动态分享。Building next-gen native apps with Stage Model & ArkWeb.',
    location: 'Shenzhen, China',
    website: 'https://developer.huawei.com',
    joinedDate: '2024年6月加入',
    verified: true,
    verifiedType: 'gold',
    followersCount: 482000,
    followingCount: 92,
    postsCount: 2340,
    isFollowing: true,
    isMe: false
  };

  const uAiLab: XUser = {
    id: 'u_ailab',
    name: '模型研究通讯',
    screenName: 'ai_frontier',
    avatarUrl: '',
    bannerUrl: '',
    bio: 'Tracking multimodal models, agentic engineering, on-device inference, and open weights research.',
    location: 'London / Mountain View',
    website: 'https://deepmind.google',
    joinedDate: '2021年3月加入',
    verified: true,
    verifiedType: 'blue',
    followersCount: 915000,
    followingCount: 210,
    postsCount: 5412,
    isFollowing: true,
    isMe: false
  };

  const uDesign: XUser = {
    id: 'u_design',
    name: '林深 · Craft UI',
    screenName: 'linshen_craft',
    avatarUrl: '',
    bannerUrl: '',
    bio: '独立设计师 / 动效与排版控。专注暗黑模式 OLED 视觉层级、手势物理阻尼与跨端极简体验。',
    location: '上海',
    website: 'https://x.com',
    joinedDate: '2022年9月加入',
    verified: true,
    verifiedType: 'blue',
    followersCount: 68400,
    followingCount: 340,
    postsCount: 1128,
    isFollowing: false,
    isMe: false
  };

  const uSys: XUser = {
    id: 'u_sys',
    name: 'Silicon Kernel',
    screenName: 'silicon_kernel',
    avatarUrl: '',
    bannerUrl: '',
    bio: 'ARM64 microarchitecture, mobile SoCs, Rust, compilers, and low-latency graphics pipelines.',
    location: 'Tokyo',
    website: 'https://github.com',
    joinedDate: '2020年1月加入',
    verified: true,
    verifiedType: 'blue',
    followersCount: 234500,
    followingCount: 412,
    postsCount: 3890,
    isFollowing: true,
    isMe: false
  };

  const uAppNotes: XUser = {
    id: 'u_app_notes',
    name: '应用设计笔记',
    screenName: 'app_design_notes',
    avatarUrl: '',
    bannerUrl: '',
    bio: '记录移动应用的交互、排版与可读性。',
    location: 'everywhere',
    website: 'https://x.com',
    joinedDate: '2007年2月加入',
    verified: true,
    verifiedType: 'gold',
    followersCount: 68900000,
    followingCount: 0,
    postsCount: 15200,
    isFollowing: true,
    isMe: false
  };

  return [me, uHarmony, uAiLab, uDesign, uSys, uAppNotes];
}

export function buildPreviewTweets(users: XUser[]): XTweet[] {
  const me = users[0];
  const uHarmony = users[1];
  const uAiLab = users[2];
  const uDesign = users[3];
  const uSys = users[4];
  const uX = users[5];

  const t1: XTweet = {
    id: 'pv_1001',
    author: uHarmony,
    text: '欢迎来到纯血鸿蒙原生 X 客户端！🎉\n\n支持 HarmonyOS 沉浸光感、顶部渐进模糊、悬浮 Dock 与独立应用内 Clash 代理；点击左上角头像或「去登录」即可直连你的真实 X 账号同步实时流！ #HarmonyOS #ArkTS @X',
    createdAt: '5分钟',
    createdAtIso: '2026-11-26T19:30:00Z',
    media: [],
    poll: {
      id: 'poll_1001',
      options: [
        { index: 0, label: '熄灯纯黑 Lights Out（OLED 省电）', votes: 6420 },
        { index: 1, label: '暗夜深蓝 Dim（经典蓝灰）', votes: 3180 },
        { index: 2, label: '纯白日间 Light（高对比度）', votes: 1490 }
      ],
      totalVotes: 11090,
      votedIndex: -1,
      endsAtLabel: '剩余 1 天',
      closed: false
    },
    repostedBy: '',
    replyToHandle: '',
    replyToTweetId: '',
    replyCount: 312,
    repostCount: 1280,
    likeCount: 9420,
    bookmarkCount: 1850,
    viewCount: 284000,
    isLiked: false,
    isReposted: false,
    isBookmarked: true,
    isPinned: true,
    sourceUrl: 'https://example.com/xharmony/demo/1001'
  };

  const t2: XTweet = {
    id: 'pv_1002',
    author: uAiLab,
    text: 'On-device multimodal reasoning just crossed a major latency threshold on mobile ARM64 NPUs. Running structured tool-calling + real-time voice with sub-180ms first token latency completely locally. Full technical write-up below 👇 #AI #OnDeviceAI https://deepmind.google/research',
    createdAt: '28分钟',
    createdAtIso: '2026-11-26T19:08:00Z',
    media: [
      {
        id: 'm_1002_1',
        type: 'photo',
        url: 'https://images.unsplash.com/photo-1677442136019-21780ecad995?auto=format&fit=crop&w=1080&q=80',
        previewUrl: 'https://images.unsplash.com/photo-1677442136019-21780ecad995?auto=format&fit=crop&w=800&q=80',
        width: 1080,
        height: 720,
        durationMs: 0,
        altText: 'AI neural visualization'
      },
      {
        id: 'm_1002_2',
        type: 'photo',
        url: 'https://images.unsplash.com/photo-1518770660439-4636190af475?auto=format&fit=crop&w=1080&q=80',
        previewUrl: 'https://images.unsplash.com/photo-1518770660439-4636190af475?auto=format&fit=crop&w=800&q=80',
        width: 1080,
        height: 720,
        durationMs: 0,
        altText: 'Hardware chip architecture'
      }
    ],
    linkCard: {
      url: 'https://deepmind.google/research',
      displayDomain: 'deepmind.google',
      title: 'Sub-200ms Multimodal Agents on Mobile Silicon',
      description: 'Benchmarks, quantization strategies, and real-time audio/vision architectures for mobile devices.',
      thumbnailUrl: ''
    },
    repostedBy: 'Silicon Kernel',
    replyToHandle: '',
    replyToTweetId: '',
    replyCount: 645,
    repostCount: 4120,
    likeCount: 28900,
    bookmarkCount: 7340,
    viewCount: 1620000,
    isLiked: true,
    isReposted: false,
    isBookmarked: true,
    isPinned: false,
    sourceUrl: 'https://example.com/xharmony/demo/1002'
  };

  const t3: XTweet = {
    id: 'pv_1003',
    author: uDesign,
    text: '做移动端信息流客户端最容易忽略的三个细节：\n\n1. 纯黑背景 #000000 下，分割线不能超过 0.5vp #2F3336，否则会产生明显割裂感\n2. 数字计数建议等宽排版，点赞瞬间才不会把整行图标推着抖动\n3. 图片网格圆角 14vp 配 0.5vp 微弱内描边，暗图和纯黑背景边缘才不会糊在一起\n\n这几个细节抠完，质感立刻上一个台阶。 #UI设计 #移动端体验',
    createdAt: '1小时',
    createdAtIso: '2026-11-26T18:20:00Z',
    media: [],
    quotedTweet: {
      id: 'pv_1001',
      author: uHarmony,
      text: '欢迎来到纯血鸿蒙原生 X 客户端！支持熄灯纯黑、暗夜深蓝、纯白日间三套原生主题与真实账号实时同步。',
      createdAt: '5分钟',
      media: []
    },
    repostedBy: '',
    replyToHandle: '',
    replyToTweetId: '',
    replyCount: 89,
    repostCount: 540,
    likeCount: 3820,
    bookmarkCount: 1490,
    viewCount: 142000,
    isLiked: false,
    isReposted: false,
    isBookmarked: false,
    isPinned: false,
    sourceUrl: 'https://example.com/xharmony/demo/1003'
  };

  const t4: XTweet = {
    id: 'pv_1004',
    author: uSys,
    text: 'Testing native ArkUI 120Hz scrolling + hardware-accelerated video decoding on HarmonyOS 7.0 (API 26). Zero frame drops even with 4-photo grids and nested quote cards in the feed. #Performance #ARM64',
    createdAt: '2小时',
    createdAtIso: '2026-11-26T17:15:00Z',
    media: [
      {
        id: 'm_1004_1',
        type: 'video',
        url: 'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerBlazes.mp4',
        previewUrl: 'https://images.unsplash.com/photo-1550751827-4bd374c3f58b?auto=format&fit=crop&w=1080&q=80',
        width: 1280,
        height: 720,
        durationMs: 15000,
        altText: 'Native video preview'
      }
    ],
    repostedBy: '',
    replyToHandle: '',
    replyToTweetId: '',
    replyCount: 124,
    repostCount: 680,
    likeCount: 5190,
    bookmarkCount: 920,
    viewCount: 318000,
    isLiked: false,
    isReposted: true,
    isBookmarked: false,
    isPinned: false,
    sourceUrl: 'https://example.com/xharmony/demo/1004'
  };

  const t5: XTweet = {
    id: 'pv_1005',
    author: uX,
    text: 'Everything app energy. Share photos, long-form posts, live conversations, and instant DMs — all from one timeline.',
    createdAt: '4小时',
    createdAtIso: '2026-11-26T15:00:00Z',
    media: [
      {
        id: 'm_1005_1',
        type: 'photo',
        url: 'https://images.unsplash.com/photo-1451187580459-43490279c0fa?auto=format&fit=crop&w=900&q=80',
        previewUrl: 'https://images.unsplash.com/photo-1451187580459-43490279c0fa?auto=format&fit=crop&w=600&q=80',
        width: 900,
        height: 600,
        durationMs: 0,
        altText: 'Global network view'
      },
      {
        id: 'm_1005_2',
        type: 'photo',
        url: 'https://images.unsplash.com/photo-1534972195531-d756b9bfa9f2?auto=format&fit=crop&w=900&q=80',
        previewUrl: 'https://images.unsplash.com/photo-1534972195531-d756b9bfa9f2?auto=format&fit=crop&w=600&q=80',
        width: 900,
        height: 600,
        durationMs: 0,
        altText: 'Developer screen'
      },
      {
        id: 'm_1005_3',
        type: 'photo',
        url: 'https://images.unsplash.com/photo-1519389950473-47ba0277781c?auto=format&fit=crop&w=900&q=80',
        previewUrl: 'https://images.unsplash.com/photo-1519389950473-47ba0277781c?auto=format&fit=crop&w=600&q=80',
        width: 900,
        height: 600,
        durationMs: 0,
        altText: 'Team collaboration'
      },
      {
        id: 'm_1005_4',
        type: 'photo',
        url: 'https://images.unsplash.com/photo-1526374965328-7f61d4dc18c5?auto=format&fit=crop&w=900&q=80',
        previewUrl: 'https://images.unsplash.com/photo-1526374965328-7f61d4dc18c5?auto=format&fit=crop&w=600&q=80',
        width: 900,
        height: 600,
        durationMs: 0,
        altText: 'Digital streams'
      }
    ],
    repostedBy: '',
    replyToHandle: '',
    replyToTweetId: '',
    replyCount: 4820,
    repostCount: 19400,
    likeCount: 184000,
    bookmarkCount: 6200,
    viewCount: 24500000,
    isLiked: false,
    isReposted: false,
    isBookmarked: false,
    isPinned: false,
    sourceUrl: 'https://example.com/xharmony/demo/1005'
  };

  const t6: XTweet = {
    id: 'pv_1006',
    author: me,
    text: '刚刚在 Mac Apple Silicon 上配置好了 DevEco Studio 26.0.1，第一个项目就直接撸了一个完整的原生 X 鸿蒙应用！体验丝滑 🚀 #HarmonyOS #X客户端',
    createdAt: '6小时',
    createdAtIso: '2026-11-26T13:10:00Z',
    media: [],
    repostedBy: '',
    replyToHandle: '',
    replyToTweetId: '',
    replyCount: 18,
    repostCount: 45,
    likeCount: 296,
    bookmarkCount: 31,
    viewCount: 8420,
    isLiked: true,
    isReposted: false,
    isBookmarked: false,
    isPinned: false,
    sourceUrl: 'https://example.com/xharmony/demo/1006'
  };

  return [t1, t2, t3, t4, t5, t6];
}

export function buildPreviewReplies(users: XUser[], tweetId: string): XTweet[] {
  const uDesign = users[3];
  const uSys = users[4];
  const uAiLab = users[2];
  return [
    {
      id: `${tweetId}_r1`,
      author: uDesign,
      text: '熄灯纯黑模式配 0.5vp 细线真的太舒服了，OLED 屏幕上几乎看不出边框边界！',
      createdAt: '12分钟',
      createdAtIso: '2026-11-26T19:22:00Z',
      media: [],
      repostedBy: '',
      replyToHandle: 'HarmonyOS_Dev',
      replyToTweetId: tweetId,
      replyCount: 4,
      repostCount: 9,
      likeCount: 142,
      bookmarkCount: 8,
      viewCount: 3820,
      isLiked: false,
      isReposted: false,
      isBookmarked: false,
      isPinned: false,
      sourceUrl: `https://example.com/xharmony/demo/${tweetId}_r1`
    },
    {
      id: `${tweetId}_r2`,
      author: uSys,
      text: '这个方案最棒的地方是利用后台同源 ArkWeb 自动捕获动态 queryId，X 前端更新也不会马上挂掉 👍',
      createdAt: '21分钟',
      createdAtIso: '2026-11-26T19:13:00Z',
      media: [],
      repostedBy: '',
      replyToHandle: 'HarmonyOS_Dev',
      replyToTweetId: tweetId,
      replyCount: 2,
      repostCount: 15,
      likeCount: 218,
      bookmarkCount: 27,
      viewCount: 5410,
      isLiked: true,
      isReposted: false,
      isBookmarked: false,
      isPinned: false,
      sourceUrl: `https://example.com/xharmony/demo/${tweetId}_r2`
    },
    {
      id: `${tweetId}_r3`,
      author: uAiLab,
      text: 'Looking forward to testing this with live timelines and Grok integration on HarmonyOS!',
      createdAt: '35分钟',
      createdAtIso: '2026-11-26T18:59:00Z',
      media: [],
      repostedBy: '',
      replyToHandle: 'HarmonyOS_Dev',
      replyToTweetId: tweetId,
      replyCount: 1,
      repostCount: 3,
      likeCount: 84,
      bookmarkCount: 5,
      viewCount: 2190,
      isLiked: false,
      isReposted: false,
      isBookmarked: false,
      isPinned: false,
      sourceUrl: `https://example.com/xharmony/demo/${tweetId}_r3`
    }
  ];
}

export function buildPreviewTrends(): XTrendItem[] {
  return [
    { id: 'tr_1', rank: 1, category: '科技 · 正在流行', topic: '#HarmonyOS', query: 'HarmonyOS', postVolumeLabel: '18.6万 帖子', isHot: true },
    { id: 'tr_2', rank: 2, category: '人工智能 · 热门', topic: 'On-Device Multimodal AI', query: 'AI', postVolumeLabel: '34.2万 帖子', isHot: true },
    { id: 'tr_3', rank: 3, category: '开发工具 · 趋势', topic: 'DevEco Studio 26.0', query: 'DevEco', postVolumeLabel: '6.4万 帖子', isHot: true },
    { id: 'tr_4', rank: 4, category: '设计 · 热门', topic: '#UI设计', query: 'UI设计', postVolumeLabel: '4.1万 帖子', isHot: false },
    { id: 'tr_5', rank: 5, category: '硬件 · 趋势', topic: 'Apple Silicon ARM64', query: 'ARM64', postVolumeLabel: '9.8万 帖子', isHot: false },
    { id: 'tr_6', rank: 6, category: '全球 · 趋势', topic: 'Grok AI', query: 'Grok', postVolumeLabel: '52.1万 帖子', isHot: false },
    { id: 'tr_7', rank: 7, category: '开源 · 趋势', topic: 'ArkTS Strict Mode', query: 'ArkTS', postVolumeLabel: '2.3万 帖子', isHot: false }
  ];
}

export function buildPreviewNotifications(users: XUser[]): XNotification[] {
  return [
    {
      id: 'nf_1',
      type: 'like',
      actor: users[1],
      extraActorCount: 14,
      summaryText: 'HarmonyOS Dev 和其他 14 人喜欢了你的帖子',
      tweetSnippet: '刚刚在 Mac Apple Silicon 上配置好了 DevEco Studio 26.0.1，第一个项目就直接撸了一个完整的原生 X 鸿蒙应用！',
      tweetId: 'pv_1006',
      createdAt: '8分钟',
      isRead: false
    },
    {
      id: 'nf_2',
      type: 'repost',
      actor: users[4],
      extraActorCount: 5,
      summaryText: 'Silicon Kernel 和其他 5 人转帖了你的帖子',
      tweetSnippet: '刚刚在 Mac Apple Silicon 上配置好了 DevEco Studio 26.0.1，第一个项目就直接撸了一个完整的原生 X 鸿蒙应用！',
      tweetId: 'pv_1006',
      createdAt: '32分钟',
      isRead: false
    },
    {
      id: 'nf_3',
      type: 'mention',
      actor: users[3],
      extraActorCount: 0,
      summaryText: '林深 · Craft UI 在回复中提到了你',
      tweetSnippet: '@harmony_dev 熄灯纯黑模式配 0.5vp 细线真的太舒服了，赞！',
      tweetId: 'pv_1003',
      createdAt: '1小时',
      isRead: false
    },
    {
      id: 'nf_4',
      type: 'follow',
      actor: users[2],
      extraActorCount: 2,
      summaryText: 'DeepMind Pulse 和其他 2 人关注了你',
      tweetSnippet: '',
      tweetId: '',
      createdAt: '3小时',
      isRead: true
    }
  ];
}

export function buildPreviewDMs(users: XUser[]): XDMConversation[] {
  return [
    {
      id: 'dm_1',
      peer: users[1],
      lastMessageText: '登录真实 X 账号后，私信列表也会自动通过同源桥接拉取你的真实对话！',
      lastMessageTime: '10分钟',
      unreadCount: 1,
      messages: [
        {
          id: 'm1',
          senderId: users[1].id,
          isMine: false,
          text: '欢迎体验 X 鸿蒙原生客户端 👋',
          createdAt: '19:05'
        },
        {
          id: 'm2',
          senderId: users[0].id,
          isMine: true,
          text: '你好！原生的滑动手感和暗黑主题都很舒服。',
          createdAt: '19:12'
        },
        {
          id: 'm3',
          senderId: users[1].id,
          isMine: false,
          text: '登录真实 X 账号后，私信列表也会自动通过同源桥接拉取你的真实对话！',
          createdAt: '19:20'
        }
      ]
    },
    {
      id: 'dm_2',
      peer: users[3],
      lastMessageText: '三套主题的对比度已经按 OLED 标准调校好了。',
      lastMessageTime: '2小时',
      unreadCount: 0,
      messages: [
        {
          id: 'm4',
          senderId: users[3].id,
          isMine: false,
          text: '三套主题的对比度已经按 OLED 标准调校好了。',
          createdAt: '17:30'
        }
      ]
    }
  ];
}
