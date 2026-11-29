import { XTimelinePage, MediaType, VerifiedType, XMediaItem, XQuotedTweet, XTweet, XUser } from '../models/XModels';
import { xOAuth } from './XOAuthService';

const USER_FIELDS = 'id,name,username,created_at,description,location,url,profile_image_url,profile_banner_url,public_metrics,verified,verified_type';
const TIMELINE_QUERY = 'max_results=20&post.fields=id,text,created_at,attachments,public_metrics,note_post' +
  '&expansions=author_id,attachments.media_keys,referenced_posts,in_reply_to_user_id' +
  '&media.fields=media_key,type,url,preview_image_url,variants,width,height,alt_text,duration_ms' +
  '&user.fields=' + USER_FIELDS;

interface UserMetrics {
  followers_count?: number;
  following_count?: number;
  post_count?: number;
  tweet_count?: number;
}

interface ApiUser {
  id?: string;
  name?: string;
  username?: string;
  description?: string;
  location?: string;
  url?: string;
  profile_image_url?: string;
  profile_banner_url?: string;
  created_at?: string;
  verified?: boolean;
  verified_type?: string;
  public_metrics?: UserMetrics;
}

interface PostMetrics {
  reply_count?: number;
  repost_count?: number;
  retweet_count?: number;
  like_count?: number;
  bookmark_count?: number;
  impression_count?: number;
}

interface PostNote {
  text?: string;
}

interface PostReference {
  id: string;
  type: string;
}

interface PostAttachments {
  media_keys?: string[];
}

interface ApiPost {
  id?: string;
  text?: string;
  author_id?: string;
  username?: string;
  created_at?: string;
  in_reply_to_user_id?: string;
  note_post?: PostNote;
  note_tweet?: PostNote;
  referenced_posts?: PostReference[];
  referenced_tweets?: PostReference[];
  public_metrics?: PostMetrics;
  attachments?: PostAttachments;
}

interface MediaVariant {
  bit_rate?: number;
  content_type?: string;
  url?: string;
}

interface ApiMedia {
  media_key: string;
  type?: string;
  url?: string;
  preview_image_url?: string;
  variants?: MediaVariant[];
  width?: number;
  height?: number;
  alt_text?: string;
  duration_ms?: number;
}

interface ApiIncludes {
  users?: ApiUser[];
  media?: ApiMedia[];
  posts?: ApiPost[];
  tweets?: ApiPost[];
}

interface ApiPageMeta {
  next_token?: string;
  result_count?: number;
}

interface ApiProblem {
  status?: number;
}

interface ViewerResponse {
  data?: ApiUser;
  errors?: ApiProblem[];
}

interface TimelineResponse {
  data?: ApiPost[];
  includes?: ApiIncludes;
  meta?: ApiPageMeta;
  errors?: ApiProblem[];
}

function dateLabel(value: string, joined: boolean = false): string {
  const date = new Date(value);
  if (isNaN(date.getTime())) return '';
  if (joined) return `${date.getFullYear()}年${date.getMonth() + 1}月加入`;
  const diff = Math.max(0, Date.now() - date.getTime());
  if (diff < 60000) return '刚刚';
  if (diff < 3600000) return `${Math.floor(diff / 60000)} 分钟前`;
  if (diff < 86400000) return `${Math.floor(diff / 3600000)} 小时前`;
  return `${date.getFullYear()}/${date.getMonth() + 1}/${date.getDate()}`;
}

function userFromApi(user: ApiUser | undefined, id: string, username: string, viewerId: string): XUser {
  const handle = user?.username || username;
  const badge = user?.verified_type;
  let verifiedType: VerifiedType = 'none';
  if (badge === 'business' || badge === 'gold') verifiedType = 'gold';
  else if (badge === 'government' || badge === 'gray') verifiedType = 'gray';
  else if (user?.verified || badge === 'blue') verifiedType = 'blue';
  return {
    id: user?.id || id, name: user?.name || handle || '作者信息暂不可用', screenName: handle,
    avatarUrl: user?.profile_image_url || '', bannerUrl: user?.profile_banner_url || '',
    bio: user?.description || '', location: user?.location || '', website: user?.url || '',
    joinedDate: dateLabel(user?.created_at || '', true), verified: verifiedType !== 'none', verifiedType: verifiedType,
    followersCount: user?.public_metrics?.followers_count ?? 0, followingCount: user?.public_metrics?.following_count ?? 0,
    postsCount: user?.public_metrics?.post_count ?? user?.public_metrics?.tweet_count ?? 0,
    isFollowing: false, isMe: viewerId.length > 0 && (user?.id || id) === viewerId
  };
}

export function unresolvedPublicProfile(username: string): XUser {
  return userFromApi(undefined, '', username, '');
}

function mediaFromApi(item: ApiMedia): XMediaItem | undefined {
  let type: MediaType = 'photo';
  let source = item.url || '';
  if (item.type === 'video' || item.type === 'animated_gif') {
    type = item.type === 'video' ? 'video' : 'gif';
    let bestMp4: MediaVariant | undefined = undefined;
    let streaming = '';
    for (const variant of item.variants || []) {
      if (!variant?.url) continue;
      if (variant.content_type === 'video/mp4' && (!bestMp4 || (variant.bit_rate ?? 0) > (bestMp4.bit_rate ?? 0))) {
        bestMp4 = variant;
      } else if (variant.content_type === 'application/x-mpegURL' || variant.content_type === 'application/vnd.apple.mpegurl') {
        streaming = variant.url;
      }
    }
    source = bestMp4?.url || streaming || source;
  }
  if (!source) return undefined;
  return {
    id: item.media_key, type: type, url: source, previewUrl: item.preview_image_url || (type === 'photo' ? source : ''),
    width: item.width ?? 0, height: item.height ?? 0, altText: item.alt_text || '', durationMs: item.duration_ms ?? 0
  };
}

function apiResponseError(errors: ApiProblem[] | undefined): Error {
  const status = errors?.find((problem: ApiProblem) => typeof problem?.status === 'number')?.status;
  return new Error(status ? `X API HTTP ${status}` : 'X API 返回了不能读取的数据');
}

class TimelineIncludes {
  private users: Map<string, ApiUser> = new Map<string, ApiUser>();
  private posts: Map<string, ApiPost> = new Map<string, ApiPost>();
  private media: Map<string, XMediaItem> = new Map<string, XMediaItem>();

  constructor(includes: ApiIncludes | undefined) {
    for (const item of includes?.users || []) {
      if (item?.id) this.users.set(item.id, item);
    }
    for (const item of includes?.posts || includes?.tweets || []) {
      if (item?.id) this.posts.set(item.id, item);
    }
    for (const item of includes?.media || []) {
      if (!item?.media_key) continue;
      const media = mediaFromApi(item);
      if (media) this.media.set(item.media_key, media);
    }
  }

  private attachedMedia(post: ApiPost): XMediaItem[] {
    const items: XMediaItem[] = [];
    for (const key of post.attachments?.media_keys || []) {
      const found = this.media.get(key);
      if (found) items.push(found);
    }
    return items;
  }

  private author(post: ApiPost, viewerId: string): XUser {
    const id = post.author_id || '';
    return userFromApi(this.users.get(id), id, post.username || '', viewerId);
  }

  private text(post: ApiPost): string {
    return post.note_post?.text || post.note_tweet?.text || post.text || '';
  }

  tweet(post: ApiPost, viewerId: string): XTweet | undefined {
    if (!post?.id || typeof post.id !== 'string') return undefined;
    const references = post.referenced_posts || post.referenced_tweets || [];
    const repost = references.find((ref: PostReference) => ref.type === 'reposted' || ref.type === 'retweeted');
    const original = repost ? this.posts.get(repost.id) : undefined;
    const source = original || post;
    const author = this.author(source, viewerId);
    const sourceRefs = source.referenced_posts || source.referenced_tweets || [];
    const quote = sourceRefs.find((ref: PostReference) => ref.type === 'quoted');
    const reply = sourceRefs.find((ref: PostReference) => ref.type === 'replied_to');
    const quoted = quote ? this.posts.get(quote.id) : undefined;
    let quotedTweet: XQuotedTweet | undefined = undefined;
    if (quoted?.id) {
      quotedTweet = { id: quoted.id, author: this.author(quoted, viewerId), text: this.text(quoted),
        createdAt: dateLabel(quoted.created_at || ''), media: this.attachedMedia(quoted) };
    }
    const metrics = source.public_metrics;
    const text = this.text(source);
    const media = this.attachedMedia(source);
    if (!text && media.length === 0 && !quotedTweet) return undefined;
    return {
      id: post.id, author: author, text: text, createdAt: dateLabel(source.created_at || ''),
      createdAtIso: source.created_at || '', media: media, quotedTweet: quotedTweet,
      repostedBy: original ? this.author(post, viewerId).name : '',
      replyToHandle: this.users.get(source.in_reply_to_user_id || '')?.username || '',
      replyToTweetId: reply?.id || '', replyCount: metrics?.reply_count ?? 0,
      repostCount: metrics?.repost_count ?? metrics?.retweet_count ?? 0,
      likeCount: metrics?.like_count ?? 0, bookmarkCount: metrics?.bookmark_count ?? 0, viewCount: metrics?.impression_count ?? 0,
      isLiked: false, isReposted: false, isBookmarked: false, isPinned: false,
      sourceUrl: author.screenName ? `https://x.com/${author.screenName}/status/${source.id}` : `https://x.com/i/web/status/${source.id}`
    };
  }
}

export class XPublicApiService {
  async getViewer(): Promise<XUser> {
    const raw = await xOAuth.getApiJson('/2/users/me?user.fields=' + USER_FIELDS);
    const result = JSON.parse(raw) as ViewerResponse;
    const viewer = result?.data;
    if (typeof viewer?.id !== 'string' || !/^[0-9]{1,19}$/.test(viewer.id) ||
      typeof viewer.username !== 'string' || !viewer.username.trim()) throw apiResponseError(result?.errors);
    return userFromApi(viewer, viewer.id, viewer.username, viewer.id);
  }

  async getFollowingTimeline(userId: string, cursor: string = ''): Promise<XTimelinePage> {
    if (!/^[0-9]{1,19}$/.test(userId)) throw new Error('缺少有效的 X 账号 ID');
    const path = `/2/users/${userId}/timelines/reverse_chronological?${TIMELINE_QUERY}` +
      (cursor ? '&pagination_token=' + encodeURIComponent(cursor) : '');
    const result = JSON.parse(await xOAuth.getApiJson(path)) as TimelineResponse;
    const data = result?.data;
    const cursorNext = result?.meta?.next_token || '';
    if (data === undefined && result?.meta?.result_count === 0 && !result.errors?.length) {
      return { tweets: [], nextCursor: cursorNext };
    }
    if (!Array.isArray(data) || (data.length === 0 && result.errors?.length)) throw apiResponseError(result?.errors);
    const includes = new TimelineIncludes(result.includes);
    const tweets: XTweet[] = [];
    for (const item of data) {
      const tweet = includes.tweet(item, userId);
      if (tweet) tweets.push(tweet);
    }
    if (data.length > 0 && tweets.length === 0) throw apiResponseError(result.errors);
    return { tweets: tweets, nextCursor: cursorNext };
  }
}

export const xPublicApi = new XPublicApiService();
