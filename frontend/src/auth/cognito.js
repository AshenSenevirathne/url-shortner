// Settings for oidc-client-ts, the library that talks to Cognito for us.
// main.jsx passes cognitoAuthConfig to <AuthProvider>, and from then on the
// library handles the login redirect, the token exchange, and token storage.
//
// Every value comes from a VITE_* environment variable, which scripts/deploy.sh
// fills in from the Terraform outputs. Nothing here is a secret: all of it ends
// up inside the JavaScript bundle that every visitor downloads.

// Function declarations are hoisted, so required() can be called above the line
// where it is written.
const region = required("VITE_COGNITO_REGION");
const userPoolId = required("VITE_COGNITO_USER_POOL_ID");
const client_id = required("VITE_COGNITO_CLIENT_ID");
const redirect_uri = required("VITE_COGNITO_REDIRECT_URI");
const signOutUri = required("VITE_COGNITO_SIGN_OUT_URI");

// Stop immediately with a clear message instead of letting a missing value
// become a confusing failure later, such as a redirect_mismatch at the Cognito
// login page. Note this runs in the browser, not during the build, so a bundle
// built without these variables compiles fine and then throws on load.
function required(name) {
  const value = import.meta.env[name];
  if (!value) {
    throw new Error(`[auth] Missing ${name}.`);
  }
  return value;
}

// Cognito sends the user back to our site with ?code=...&state=... in the
// address bar. The library has already used those by the time this runs, so we
// rewrite the URL to the bare path. replaceState does not reload the page and
// leaves no extra entry in the back button history.
function onSigninCallback() {
  window.history.replaceState({}, document.title, window.location.pathname);
}

export const cognitoAuthConfig = {
  // The library fetches this URL + /.well-known/openid-configuration to
  // discover where Cognito's authorize, token, and logout endpoints live, so we
  // never hardcode them.
  authority: `https://cognito-idp.${region}.amazonaws.com/${userPoolId}`,

  client_id,

  // Where Cognito returns the user after login. Cognito compares this against
  // its registered callback URLs as an exact string, trailing slash included.
  redirect_uri,

  // "openid" is what makes this OpenID Connect rather than plain OAuth, and is
  // what gets us an ID token. "email" and "profile" add those claims to it.
  scope: "email openid profile",

  // Authorization Code flow. Cognito returns a short-lived code, which the
  // library swaps for tokens in a separate request. The library also adds PKCE
  // automatically, which is what makes this safe without a client secret -- and
  // a React app cannot keep a secret, since it ships its source to everyone.
  response_type: "code",

  // On sign out, tell Cognito to invalidate the refresh token rather than just
  // forgetting it locally. Without this, a copy of the token would stay valid
  // for its full 30 day lifetime.
  revokeTokensOnSignout: true,
  revokeTokenTypes: ["refresh_token"],

  onSigninCallback,
};

// Extra parameters for auth.signoutRedirect(), used by the Sign out button.
//
// Cognito publishes an end_session_endpoint, so the library finds the /logout
// URL on its own. But Cognito ignores the standard OIDC post_logout_redirect_uri
// parameter and drops the user on its login page instead, so we have to pass its
// own non-standard pair: client_id and logout_uri.
export const signOutArgs = {
  extraQueryParams: { client_id, logout_uri: signOutUri },
};
