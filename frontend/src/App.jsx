import { useAuth } from "react-oidc-context";
import Dashboard from "./components/Dashboard";

// The gate in front of the app. It does not render any of the URL shortener
// itself -- it only decides which of four things the visitor should see:
//
//   1. a spinner, while the auth library works out whether we are signed in
//   2. an error, if that went wrong
//   3. the Dashboard, if we are signed in
//   4. a sign-in prompt, if we are not
//
// useAuth() reads the state that <AuthProvider> in main.jsx keeps, so every
// branch below is driven by the library rather than by our own state.

// Shared shell for the three signed-out screens: a centred card on the same
// slate background the Dashboard uses, so the app looks like one piece before
// and after signing in. Pulled out so each screen below is only its content.
function Screen({ children }) {
  return (
    <div className="flex min-h-screen items-center justify-center bg-slate-50 px-4">
      <div className="w-full max-w-sm rounded-lg border border-slate-200 bg-white p-8 text-center shadow-sm">
        {children}
      </div>
    </div>
  );
}

function App() {
  const auth = useAuth();

  // True on first load while the library checks storage for an existing
  // session, and again on the way back from Cognito while it exchanges the
  // code for tokens. Usually over in a moment.
  if (auth.isLoading) {
    return (
      <Screen>
        {/* A full light ring with one dark edge, spun by Tailwind's
            animate-spin. No image or library needed. */}
        <div className="mx-auto h-8 w-8 animate-spin rounded-full border-2 border-slate-200 border-t-slate-900" />
        <p className="mt-4 text-sm text-slate-500">Loading...</p>
      </Screen>
    );
  }

  // Set when the login flow itself failed -- an expired code, an interrupted
  // redirect, or bad configuration. Starting the flow again clears most of
  // these, so the button is the fix rather than a dead end.
  if (auth.error) {
    return (
      <Screen>
        <h1 className="text-lg font-semibold text-slate-900">
          Something went wrong
        </h1>
        <p className="mt-2 text-sm text-red-600">{auth.error.message}</p>
        <button
          onClick={() => auth.signinRedirect()}
          className="mt-6 w-full rounded-md bg-slate-900 px-4 py-2 text-sm font-medium text-white hover:bg-slate-700"
        >
          Try again
        </button>
      </Screen>
    );
  }

  // Signed in: hand over to the real app. Dashboard can safely assume
  // auth.user exists, because we never render it otherwise.
  if (auth.isAuthenticated) {
    return <Dashboard />;
  }

  // Signed out. signinRedirect() sends the browser to Cognito's hosted login
  // page; we never see or handle the password ourselves. The page also offers
  // "Create an account", so new users start here too.
  return (
    <Screen>
      <h1 className="text-lg font-semibold text-slate-900">URL Shortener</h1>
      <p className="mt-1 text-sm text-slate-500">
        Sign in to create and manage your short links.
      </p>
      <button
        onClick={() => auth.signinRedirect()}
        className="mt-6 w-full rounded-md bg-slate-900 px-4 py-2 text-sm font-medium text-white hover:bg-slate-700"
      >
        Sign in
      </button>
    </Screen>
  );
}

export default App;
