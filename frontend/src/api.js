// Every call goes to a relative /api/... path; routing to services happens outside the app
// (Vite proxy locally, nginx or the ingress in Kubernetes).
export async function api(path, { method = 'GET', body, token } = {}) {
  let res;
  try {
    res = await fetch(path, {
      method,
      headers: {
        ...(body ? { 'Content-Type': 'application/json' } : {}),
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
      },
      body: body ? JSON.stringify(body) : undefined,
    });
  } catch {
    throw Object.assign(new Error('Cannot reach FitOps. Check your connection and try again.'), { status: 0 });
  }
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    const detail = Array.isArray(data.detail) ? 'Check the highlighted fields and try again.' : data.detail;
    const fallback = res.status >= 500 ? 'This part of FitOps is not responding. Try again in a moment.' : `Request failed (${res.status}).`;
    throw Object.assign(new Error(detail ? capitalise(detail) : fallback), { status: res.status });
  }
  return data;
}

const capitalise = (text) => text.charAt(0).toUpperCase() + text.slice(1) + (/[.!?]$/.test(text) ? '' : '.');
