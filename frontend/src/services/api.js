import axios from "axios";

// Our Lambdas and API Gateway both report failures as { message }, so there is
// one field to read. Falls back to axios's own text for network errors.
function toError(failure) {
  return new Error(failure.response?.data?.message || failure.message);
}

// GET /urls -> { urls: [{ short_id, long_url }] }
export async function listUrls(token) {
  try {
    const { data } = await axios.get("/urls", {
      headers: { Authorization: `Bearer ${token}` },
    });
    return data.urls || [];
  } catch (failure) {
    throw toError(failure);
  }
}

// POST /urls -> { message, short_id, original_url }
export async function createUrl({ url, token }) {
  try {
    const { data } = await axios.post(
      "/urls",
      { url },
      { headers: { Authorization: `Bearer ${token}` } },
    );
    return data;
  } catch (failure) {
    throw toError(failure);
  }
}

// Absolute so the link is copyable. GET /r/{id} is a 301 the browser follows.
export function shortUrlFor(shortId) {
  return `${window.location.origin}/r/${shortId}`;
}
