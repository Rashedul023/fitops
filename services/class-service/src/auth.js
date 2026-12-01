import jwt from 'jsonwebtoken';

const SECRET = process.env.JWT_SECRET || 'dev-only-secret-change-me-in-every-env-32b';

// Reads "Authorization: Bearer <token>" (issued by member-service) and sets req.memberId.
export function requireMember(req, res, next) {
  const header = req.get('authorization') || '';
  if (!header.startsWith('Bearer ')) {
    return res.status(401).json({ detail: 'missing token' });
  }
  try {
    const payload = jwt.verify(header.slice(7), SECRET, { algorithms: ['HS256'] });
    req.memberId = Number(payload.sub);
    return next();
  } catch {
    return res.status(401).json({ detail: 'invalid token' });
  }
}
