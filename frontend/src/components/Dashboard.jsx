import { useEffect, useState } from "react";
import { useAuth } from "react-oidc-context";
import { signOutArgs } from "../auth/cognito";
import { createUrl, listUrls, shortUrlFor } from "../services/api";

// The whole signed-in app lives in this one component. It does three things:
//   1. shows who is signed in, and lets them sign out
//   2. creates a new short link from a long URL
//   3. lists the short links this user has already created
export default function Dashboard() {
  // react-oidc-context holds the signed-in user. The ID token is the proof of
  // identity we send to the API; API Gateway verifies it before our Lambda runs.
  const auth = useAuth();
  const email = auth.user?.profile?.email;
  const token = auth.user?.id_token;

  // --- The list of links we loaded from the API -------------------------
  const [savedUrls, setSavedUrls] = useState([]);
  const [loading, setLoading] = useState(true);
  const [listError, setListError] = useState("");

  // --- The "create a short link" form -----------------------------------
  const [longUrl, setLongUrl] = useState(""); // what the user typed
  const [saving, setSaving] = useState(false);
  const [formError, setFormError] = useState("");

  // Which row just had its link copied, so we can show "Copied" on that one.
  const [copiedId, setCopiedId] = useState("");

  // Asks the API for this user's links and puts them in state. Called once on
  // load, and again after a new link is created so the list stays current.
  function loadUrls() {
    listUrls(token)
      .then((urls) => {
        setSavedUrls(urls);
        setListError("");
      })
      .catch((failure) => setListError(failure.message))
      .finally(() => setLoading(false));
  }

  // Runs once when the screen opens, and again only if the token changes.
  // loadUrls is deliberately not a dependency: it is a new function on every
  // render, so listing it would make this effect loop forever.
  useEffect(() => {
    loadUrls();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [token]);

  // Create flow: block the browser's own form submit, send the URL to the API,
  // clear the box, then reload the list so the new link appears.
  async function handleSubmit(event) {
    event.preventDefault();
    setSaving(true);
    setFormError("");

    try {
      await createUrl({ url: longUrl, token });
      setLongUrl("");
      loadUrls();
    } catch (failure) {
      setFormError(failure.message);
    } finally {
      setSaving(false);
    }
  }

  // Puts the short link on the clipboard and flips the button label for two
  // seconds. navigator.clipboard needs a secure context, which https gives us.
  async function copyLink(shortUrl, shortId) {
    await navigator.clipboard.writeText(shortUrl);
    setCopiedId(shortId);
    setTimeout(() => setCopiedId(""), 2000);
  }

  // The list card shows one of four things, depending on where we are.
  function renderUrlList() {
    if (loading) {
      return <p className="p-6 text-sm text-slate-500">Loading URLs...</p>;
    }

    if (listError) {
      return <p className="p-6 text-sm text-red-600">{listError}</p>;
    }

    if (savedUrls.length === 0) {
      return <p className="p-6 text-sm text-slate-500">No short URLs yet.</p>;
    }

    return (
      <ul className="divide-y divide-slate-200">
        {savedUrls.map((item) => {
          // short_id is the random code; long_url is where it points.
          const shortUrl = shortUrlFor(item.short_id);
          const copied = copiedId === item.short_id;

          return (
            <li
              key={item.short_id}
              className="flex items-center gap-4 px-6 py-4 transition-colors hover:bg-slate-50"
            >
              {/* min-w-0 lets the long URL truncate instead of stretching the row. */}
              <div className="min-w-0 flex-1">
                <a
                  href={shortUrl}
                  target="_blank"
                  rel="noreferrer"
                  className="block truncate font-mono text-sm font-medium text-blue-600 hover:underline"
                >
                  {shortUrl}
                </a>
                {/* title shows the full address on hover when it is cut off. */}
                <p
                  className="mt-1 truncate text-sm text-slate-500"
                  title={item.long_url}
                >
                  <span aria-hidden="true" className="text-slate-400">
                    &#8618;{" "}
                  </span>
                  {item.long_url}
                </p>
              </div>

              <button
                onClick={() => copyLink(shortUrl, item.short_id)}
                className={`shrink-0 rounded-md border px-3 py-1.5 text-sm transition-colors ${
                  copied
                    ? "border-green-200 bg-green-50 text-green-700"
                    : "border-slate-300 text-slate-700 hover:bg-white"
                }`}
              >
                {copied ? "Copied" : "Copy"}
              </button>
            </li>
          );
        })}
      </ul>
    );
  }

  return (
    <div className="min-h-screen bg-slate-50">
      {/* Top bar: who you are, and the way out. */}
      <nav className="border-b border-slate-200 bg-white">
        <div className="mx-auto flex max-w-3xl items-center justify-between gap-4 px-4 py-4">
          <span className="font-semibold text-slate-900">URL Shortener</span>
          <div className="flex min-w-0 items-center gap-4">
            {email && (
              <span className="truncate text-sm text-slate-500">{email}</span>
            )}
            <button
              onClick={() => auth.signoutRedirect(signOutArgs)}
              className="shrink-0 rounded-md border border-slate-300 px-3 py-1.5 text-sm text-slate-700 hover:bg-slate-50"
            >
              Sign out
            </button>
          </div>
        </div>
      </nav>

      <div className="mx-auto max-w-3xl px-4 py-12">
        <h1 className="text-2xl font-bold text-slate-900">URL Shortener</h1>
        <p className="mt-1 text-sm text-slate-500">
          Create short links and browse the ones you already have.
        </p>

        {/* Create form. onSubmit fires on the button and on Enter. */}
        <form
          onSubmit={handleSubmit}
          className="mt-8 rounded-lg border border-slate-200 bg-white p-6 shadow-sm"
        >
          <h2 className="mb-4 text-lg font-semibold text-slate-900">
            Create a short URL
          </h2>

          <div className="flex flex-col gap-3 sm:flex-row">
            {/* type="url" + required let the browser validate before we submit. */}
            <input
              type="url"
              required
              value={longUrl}
              onChange={(event) => setLongUrl(event.target.value)}
              placeholder="https://example.com/a-very-long-link"
              className="flex-1 rounded-md border border-slate-300 px-3 py-2 text-sm text-slate-900 outline-none focus:border-slate-900"
            />
            <button
              type="submit"
              disabled={saving}
              className="rounded-md bg-slate-900 px-4 py-2 text-sm font-medium text-white hover:bg-slate-700 disabled:opacity-50"
            >
              {saving ? "Creating..." : "Shorten"}
            </button>
          </div>

          {formError && <p className="mt-3 text-sm text-red-600">{formError}</p>}
        </form>

        {/* List card: a heading with the count, then whatever renderUrlList decides. */}
        <div className="mt-8 overflow-hidden rounded-lg border border-slate-200 bg-white shadow-sm">
          <div className="border-b border-slate-200 px-6 py-4">
            <h2 className="text-lg font-semibold text-slate-900">
              Short URLs{" "}
              <span className="text-sm font-normal text-slate-500">
                ({savedUrls.length})
              </span>
            </h2>
          </div>

          {renderUrlList()}
        </div>
      </div>
    </div>
  );
}
