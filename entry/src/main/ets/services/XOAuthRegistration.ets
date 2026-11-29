export const X_NATIVE_RETURN_URI: string = 'com.xharmony.opensource://oauth/callback';
export const X_OAUTH_SCOPE: string = 'tweet.read users.read offline.access';

export interface XOAuthRegistration {
  clientId: string;
  redirectUri: string;
}
