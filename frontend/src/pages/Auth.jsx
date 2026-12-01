import { useState } from 'react';
import { api } from '../api.js';

export default function Auth({ onLogin }) {
  const [mode, setMode] = useState('login');
  const [form, setForm] = useState({ name: '', email: '', phone: '', password: '' });
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const signup = mode === 'register';
  const set = (key) => (e) => setForm({ ...form, [key]: e.target.value });

  const submit = async (e) => {
    e.preventDefault();
    setError('');
    setBusy(true);
    try {
      const body = signup ? form : { email: form.email, password: form.password };
      const data = await api(`/api/auth/${signup ? 'register' : 'login'}`, { method: 'POST', body });
      onLogin(data.access_token);
    } catch (err) {
      setError(err.message);
      setBusy(false);
    }
  };

  return (
    <div className="auth">
      <section className="auth-board" aria-hidden="true">
        <span className="wordmark large">FitOps</span>
        <ul className="board-list">
          <li><span className="board-time">07:00</span> Morning HIIT</li>
          <li><span className="board-time">09:00</span> Sunrise Yoga</li>
          <li><span className="board-time">18:00</span> Strength Basics</li>
          <li><span className="board-time">19:30</span> Evening Zumba</li>
        </ul>
        <p className="board-note">Every class, every day. Book your spot before it fills.</p>
      </section>

      <section className="auth-form-wrap">
        <form className="auth-form" onSubmit={submit} noValidate={false}>
          <h1>{signup ? 'Create your account' : 'Log in'}</h1>
          <p className="quiet">{signup ? 'It takes a minute. Then pick a plan and book.' : 'Welcome back. Your classes are waiting.'}</p>

          {signup && (
            <label>Full name
              <input value={form.name} onChange={set('name')} autoComplete="name" required minLength={2} />
            </label>
          )}
          <label>Email
            <input type="email" value={form.email} onChange={set('email')} autoComplete="email" required />
          </label>
          {signup && (
            <label>Phone <span className="optional">(optional)</span>
              <input type="tel" value={form.phone} onChange={set('phone')} autoComplete="tel" />
            </label>
          )}
          <label>Password
            <input type="password" value={form.password} onChange={set('password')}
                   autoComplete={signup ? 'new-password' : 'current-password'} required minLength={6} />
            {signup && <span className="hint">At least 6 characters</span>}
          </label>

          {error && <p className="form-error" role="alert">{error}</p>}
          <button type="submit" className="primary wide" disabled={busy}>
            {busy ? 'One moment…' : signup ? 'Create account' : 'Log in'}
          </button>
          <p className="switch">
            {signup ? 'Already a member?' : 'New to FitOps?'}{' '}
            <button type="button" className="link-button"
                    onClick={() => { setMode(signup ? 'login' : 'register'); setError(''); }}>
              {signup ? 'Log in' : 'Create an account'}
            </button>
          </p>
        </form>
      </section>
    </div>
  );
}
