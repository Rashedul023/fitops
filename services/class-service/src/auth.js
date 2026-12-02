import jwt from 'jsonwebtoken';

// JWT_SECRET must come from the environment: no default value in code.
// Checked when the module loads, so the service refuses to start without it.
export function requireSecret(env = process.env) {
  const secret = env.JWT_SECRET || '';
  if (secret.length < 32) {
    throw new Error('JWT_SECRET is missing or shorter than 32 characters; set it in the environment');
  }
  return secret;
}

const SECRET = requireSecret();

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