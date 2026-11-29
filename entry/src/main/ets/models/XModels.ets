export type VerifiedType = 'none' | 'blue' | 'gold' | 'gray';
export type MediaType = 'photo' | 'video' | 'gif';
export type NotificationType = 'like' | 'repost' | 'follow' | 'reply' | 'mention' | 'quote';
export type AppMode = 'live' | 'preview';
export type XFeedPhase = 'idle' | 'loading' | 'ready' | 'empty' | 'error';
export type XLoadPhase = 'idle' | 'loading' | 'ready' | 'error';
export type XProfileTab = 'posts' | 'replies' | 'media' | 'likes';
export type MainTabIndex = 0 | 1 | 2 | 3 | 4;

export interface XUser {
  id: string;
  name: string;
  screenName: string;
  avatarUrl: string;
  bannerUrl: string;
  bio: string;
  location: string;
  website: string;
  joinedDate: string;
  verified: boolean;
  verifiedType: VerifiedType;
  followersCount: number;
  followingCount: number;
  postsCount: number;
  isFollowing: boolean;
  isMe: boolean;
}

export interface XMediaItem {
  id: string;
  type: MediaType;
  url: string;
  previewUrl: string;
  width: number;
  height: number;
  durationMs: number;
  altText: string;
}

export interface XPollOption {
  index: number;
  label: string;
  votes: number;
}

export interface XPoll {
  id: string;
  options: XPollOption[];
  totalVotes: number;
  votedIndex: number;
  endsAtLabel: string;
  closed: boolean;
}

export interface XLinkCard {
  url: string;
  displayDomain: string;
  title: string;
  description: string;
  thumbnailUrl: string;
}

export interface XQuotedTweet {
  id: string;
  author: XUser;
  text: string;
  createdAt: string;
  media: XMediaItem[];
}

export interface XTweet {
  id: string;
  author: XUser;
  text: string;
  // BCP 47 language X detected for the post ('' when unknown, e.g. preview data).
  lang?: string;
  createdAt: string;
  createdAtIso: string;
  media: XMediaItem[];
  poll?: XPoll;
  linkCard?: XLinkCard;
  quotedTweet?: XQuotedTweet;
  repostedBy: string;
  replyToHandle: string;
  replyToTweetId: string;
  replyCount: number;
  repostCount: number;
  likeCount: number;
  bookmarkCount: number;
  viewCount: number;
  isLiked: boolean;
  isReposted: boolean;
  isBookmarked: boolean;
  isPinned: boolean;
  sourceUrl: string;
}

export interface XTrendItem {
  id: string;
  rank: number;
  category: string;
  topic: string;
  query: string;
  postVolumeLabel: string;
  isHot: boolean;
}

export interface XNotification {
  id: string;
  type: NotificationType;
  actor: XUser;
  extraActorCount: number;
  summaryText: string;
  tweetSnippet: string;
  tweetId: string;
  createdAt: string;
  isRead: boolean;
}

export interface XDMMessage {
  id: string;
  senderId: string;
  isMine: boolean;
  text: string;
  createdAt: string;
}

export interface XDMConversation {
  id: string;
  peer: XUser;
  messages: XDMMessage[];
  lastMessageText: string;
  lastMessageTime: string;
  unreadCount: number;
}

export interface XSessionState {
  authMethod?: 'oauth';
  isLoggedIn: boolean;
  mode: AppMode;
  userId: string;
  accountStatusText: string;
  lastError: string;
  forYouError?: string;
  followingError?: string;
}

export interface XRichSegment {
  type: 'plain' | 'hashtag' | 'mention' | 'url';
  text: string;
  value: string;
}

export interface ComposeTarget {
  mode: 'new' | 'reply' | 'quote';
  targetTweet?: XTweet;
  initialText?: string;
}

export interface VideoPlayerPayload {
  media: XMediaItem;
  caption: string;
}

// Window rectangle (vp) of the image that was tapped, so the viewer can grow out of it and shrink back.
export interface XRect {
  x: number;
  y: number;
  width: number;
  height: number;
}

export const LIGHTBOX_ORIGIN_KEY: string = 'xLightboxOrigin';

export interface LightboxPayload {
  media: XMediaItem[];
  initialIndex: number;
  origin?: XRect;
}

export interface XTimelinePage {
  tweets: XTweet[];
  nextCursor: string;
}

// State of one open post detail page, kept per focal post ID so stacked detail pages stay separate.
export interface XDetailState {
  tweetId: string;
  tweet: XTweet;
  replies: XTweet[];
  ancestors: XTweet[];
  isLoading: boolean;
  // The focal post was deleted by the user while this page was open.
  deleted: boolean;
}

// State of one open profile page, kept per XStore.profileKey() so stacked profile pages stay separate.
export interface XProfileState {
  key: string;
  user: XUser;
  tweets: XTweet[];
  tab: XProfileTab;
  isLoading: boolean;
  // X returned no such user (missing, suspended or not visible).
  notFound: boolean;
}

export function createEmptyUser(id: string = 'guest'): XUser {
  return {
    id: id,
    name: '访客体验',
    screenName: 'harmony_guest',
    avatarUrl: '',
    bannerUrl: '',
    bio: '欢迎使用 XHarmony 演示。设置中可以配置只读授权。',
    location: 'HarmonyOS',
    website: 'https://x.com',
    joinedDate: '2026年11月加入',
    verified: false,
    verifiedType: 'none',
    followersCount: 0,
    followingCount: 0,
    postsCount: 0,
    isFollowing: false,
    isMe: true
  };
}

export function cloneTweet(t: XTweet): XTweet {
  return {
    id: t.id,
    author: t.author,
    text: t.text,
    lang: t.lang,
    createdAt: t.createdAt,
    createdAtIso: t.createdAtIso,
    media: t.media,
    poll: t.poll,
    linkCard: t.linkCard,
    quotedTweet: t.quotedTweet,
    repostedBy: t.repostedBy,
    replyToHandle: t.replyToHandle,
    replyToTweetId: t.replyToTweetId,
    replyCount: t.replyCount,
    repostCount: t.repostCount,
    likeCount: t.likeCount,
    bookmarkCount: t.bookmarkCount,
    viewCount: t.viewCount,
    isLiked: t.isLiked,
    isReposted: t.isReposted,
    isBookmarked: t.isBookmarked,
    isPinned: t.isPinned,
    sourceUrl: t.sourceUrl
  };
}

function groupThousands(value: number): string {
  const digits = `${value}`;
  let out = '';
  for (let i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 === 0) out += ',';
    out += digits.charAt(i);
  }
  return out;
}

// Chinese counts: full number below 10,000 (1,234), then 万 and 亿 with one decimal. Rounding happens before
// the unit is chosen, so 99,999,999 becomes 1亿 rather than 10000万.
export function formatCompactCount(count: number): string {
  const n = Math.round(count);
  if (!Number.isFinite(n) || n <= 0) {
    return '';
  }
  if (n < 10000) {
    return groupThousands(n);
  }
  const wan = Math.round(n / 1000) / 10;
  if (wan < 10000) {
    return `${wan.toFixed(1).replace(/\.0$/, '')}万`;
  }
  const yi = Math.round(n / 10000000) / 10;
  return `${yi.toFixed(1).replace(/\.0$/, '')}亿`;
}

// X's created_at ("Wed Oct 10 20:19:24 +0000 2018") or an ISO string; undefined when it cannot be read.
function parseTweetDate(raw: string): Date | undefined {
  if (!raw) return undefined;
  const m = /^\w{3} (\w{3}) (\d{1,2}) (\d{2}):(\d{2}):(\d{2}) ([+-])(\d{2})(\d{2}) (\d{4})$/.exec(raw.trim());
  if (m) {
    const month = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'].indexOf(m[1]);
    if (month < 0) return undefined;
    const offsetMin = (Number(m[7]) * 60 + Number(m[8])) * (m[6] === '-' ? -1 : 1);
    const utc = Date.UTC(Number(m[9]), month, Number(m[2]), Number(m[3]), Number(m[4]), Number(m[5]));
    return new Date(utc - offsetMin * 60000);
  }
  const d = new Date(raw);
  return isNaN(d.getTime()) ? undefined : d;
}

// Timeline time computed at render: 刚刚 / N分钟 / N小时 / N天, then M月D日 (YYYY年M月D日 for other years).
export function formatTweetTime(iso: string, fallback: string): string {
  const d = parseTweetDate(iso);
  if (d === undefined) return fallback;
  const now = new Date();
  const diffSec = Math.floor((now.getTime() - d.getTime()) / 1000);
  if (diffSec < 60) return '刚刚';
  if (diffSec < 3600) return `${Math.floor(diffSec / 60)}分钟`;
  if (diffSec < 86400) return `${Math.floor(diffSec / 3600)}小时`;
  if (diffSec < 86400 * 7) return `${Math.floor(diffSec / 86400)}天`;
  const monthDay = `${d.getMonth() + 1}月${d.getDate()}日`;
  return d.getFullYear() === now.getFullYear() ? monthDay : `${d.getFullYear()}年${monthDay}`;
}

// Absolute time under a focal post, like X: “下午3:21 · 2026年11月29日”.
export function formatTweetAbsoluteTime(iso: string, fallback: string): string {
  const d = parseTweetDate(iso);
  if (d === undefined) return fallback;
  const hours = d.getHours();
  const minutes = d.getMinutes();
  const clock = `${hours < 12 ? '上午' : '下午'}${hours % 12 === 0 ? 12 : hours % 12}:${minutes < 10 ? '0' : ''}${minutes}`;
  return `${clock} · ${d.getFullYear()}年${d.getMonth() + 1}月${d.getDate()}日`;
}

export const MAX_TWEET_LENGTH: number = 280;
const TWEET_URL_LENGTH: number = 23;

function isEmojiCodePoint(cp: number): boolean {
  return (cp >= 0x1F000 && cp <= 0x1FAFF) || (cp >= 0x2600 && cp <= 0x27BF) || (cp >= 0x2B00 && cp <= 0x2BFF) ||
    cp === 0x231A || cp === 0x231B || cp === 0x23F0 || cp === 0x23F3 || cp === 0x2934 || cp === 0x2935;
}

// Joiners and modifiers that extend the emoji before them (ZWJ, variation selectors, skin tones, keycap, tags).
function isEmojiExtender(cp: number): boolean {
  return cp === 0x200D || cp === 0xFE0E || cp === 0xFE0F || cp === 0x20E3 ||
    (cp >= 0x1F3FB && cp <= 0x1F3FF) || (cp >= 0xE0020 && cp <= 0xE007F);
}

// Weight of a character outside emoji under twitter-text v3: these ranges count 1, everything else
// (CJK included) counts 2.
function isLightCodePoint(cp: number): boolean {
  return cp <= 0x10FF || (cp >= 0x2000 && cp <= 0x200D) || (cp >= 0x2010 && cp <= 0x201F) ||
    (cp >= 0x2032 && cp <= 0x2037);
}

// Post length as X counts it (twitter-text v3): CJK characters and each emoji count 2, every URL counts 23.
export function weightedTweetLength(text: string): number {
  if (!text) return 0;
  let total = 0;
  // A URL ends at a space or the first non-ASCII character (CJK, full-width punctuation), as in twitter-text;
  // English punctuation at its end belongs to the sentence and is counted as text.
  const plain = text.replace(/(?:https?:\/\/|www\.)[\x21-\x7E]+/gi, (url: string): string => {
    total += TWEET_URL_LENGTH;
    const trailing = /[.,!?;:)\]}'"]+$/.exec(url);
    return trailing ? trailing[0] : '';
  });
  let prevEmoji = false;
  let joinNext = false;
  let regionalPending = false;
  let i = 0;
  while (i < plain.length) {
    const cp = plain.codePointAt(i) ?? 0;
    i += cp > 0xFFFF ? 2 : 1;
    if (prevEmoji && isEmojiExtender(cp)) {
      joinNext = cp === 0x200D;
      continue;
    }
    if (cp >= 0x1F1E6 && cp <= 0x1F1FF) {
      // A pair of regional indicators is one flag.
      if (regionalPending) {
        regionalPending = false;
        continue;
      }
      regionalPending = true;
      total += 2;
      prevEmoji = true;
      joinNext = false;
      continue;
    }
    regionalPending = false;
    if (isEmojiCodePoint(cp)) {
      if (!(prevEmoji && joinNext)) total += 2;
      prevEmoji = true;
      joinNext = false;
      continue;
    }
    prevEmoji = false;
    joinNext = false;
    total += isLightCodePoint(cp) ? 1 : 2;
  }
  return total;
}

export function formatCountOrZero(count: number): string {
  if (count <= 0) {
    return '0';
  }
  return formatCompactCount(count);
}

export function formatDurationMs(ms: number): string {
  if (ms <= 0) {
    return '0:00';
  }
  const totalSec = Math.floor(ms / 1000);
  const mins = Math.floor(totalSec / 60);
  const secs = totalSec % 60;
  return `${mins}:${secs < 10 ? '0' : ''}${secs}`;
}

export function parseRichTextSegments(text: string): XRichSegment[] {
  const result: XRichSegment[] = [];
  if (!text || text.length === 0) {
    return result;
  }
  const regex = /(https?:\/\/[^\s]+|@[A-Za-z0-9_]{1,15}|#[^\s#@.,!?;:()\[\]{}"'，。！？；：（）【】]+)/g;
  let lastIndex = 0;
  let match: RegExpExecArray | null = regex.exec(text);
  while (match !== null) {
    const start = match.index;
    if (start > lastIndex) {
      result.push({
        type: 'plain',
        text: text.substring(lastIndex, start),
        value: ''
      });
    }
    const token = match[0];
    if (token.startsWith('http://') || token.startsWith('https://')) {
      const shortDisplay = token.replace(/^https?:\/\//, '');
      result.push({
        type: 'url',
        text: shortDisplay.length > 32 ? `${shortDisplay.substring(0, 32)}…` : shortDisplay,
        value: token
      });
    } else if (token.startsWith('@')) {
      result.push({
        type: 'mention',
        text: token,
        value: token.substring(1)
      });
    } else if (token.startsWith('#')) {
      result.push({
        type: 'hashtag',
        text: token,
        value: token
      });
    }
    lastIndex = start + token.length;
    match = regex.exec(text);
  }
  if (lastIndex < text.length) {
    result.push({
      type: 'plain',
      text: text.substring(lastIndex),
      value: ''
    });
  }
  return result;
}
