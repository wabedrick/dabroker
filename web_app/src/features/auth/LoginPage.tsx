import React from 'react';
import { useForm } from 'react-hook-form';
import { zodResolver } from '@hookform/resolvers/zod';
import { z } from 'zod';
import { Link, useNavigate } from 'react-router-dom';
import { Mail, Phone, Lock, Eye, EyeOff, Loader2 } from 'lucide-react';
import { useMutation } from '@tanstack/react-query';
import { authApi } from '@/api/auth';
import { useAuthStore } from '@/store/authStore';
import { needsLoginCode } from '@/lib/loginCode';
import { extractApiError } from '@/lib/utils';
import OtpPage from './OtpPage';
import toast from 'react-hot-toast';

const schema = z.object({
  identifier: z.string().min(1, 'Email or phone is required'),
  password: z.string().min(1, 'Password is required'),
});

type FormData = z.infer<typeof schema>;

export default function LoginPage() {
  const navigate = useNavigate();
  const setAuth = useAuthStore((s) => s.setAuth);
  const [showPwd, setShowPwd] = React.useState(false);
  // Kept in memory only: router state would write the password to browser history.
  const [awaitingCode, setAwaitingCode] = React.useState<FormData | null>(null);

  const { register, handleSubmit, formState: { errors } } = useForm<FormData>({
    resolver: zodResolver(schema),
  });

  const { mutate: login, isPending } = useMutation({
    mutationFn: (data: FormData) => authApi.login(data).then((r) => r.data.data),
    onSuccess: (data) => {
      setAuth(data.user);
      toast.success(`Welcome back, ${data.user.name.split(' ')[0]}!`);
      navigate('/');
    },
    onError: (err, submitted) => {
      const msg = extractApiError(err);
      if (needsLoginCode(msg)) {
        setAwaitingCode(submitted);
        return;
      }
      if (msg.includes('OTP_VERIFICATION_REQUIRED')) {
        navigate('/auth/otp', {
          state: { identifier: submitted.identifier, purpose: 'registration' },
        });
        return;
      }
      toast.error(msg);
    },
  });

  if (awaitingCode) return <OtpPage credentials={awaitingCode} onBack={() => setAwaitingCode(null)} />;

  return (
    <div className="auth-layout">
      {/* Left — form */}
      <div className="auth-panel">
        <div className="auth-card page-enter">
          <Link to="/" style={{ display: 'inline-flex', alignItems: 'center', gap: 6, marginBottom: 40, fontSize: '1.3rem', fontWeight: 800, letterSpacing: '-0.04em', color: 'var(--color-text)' }}>
            Da<span style={{ color: 'var(--color-primary)' }}>Broker</span>
          </Link>

          <h1 style={{ fontSize: '1.8rem', marginBottom: 6 }}>Welcome back</h1>
          <p style={{ marginBottom: 36 }}>Sign in to continue to DaBroker</p>

          <form onSubmit={handleSubmit((d) => login(d))} noValidate>
            <div className="form-group" style={{ marginBottom: 18 }}>
              <label className="form-label" htmlFor="identifier">Email or Phone</label>
              <div className="input-wrapper">
                <Mail className="input-icon" size={17} />
                <input
                  id="identifier"
                  className={`form-control${errors.identifier ? ' error' : ''}`}
                  placeholder="you@email.com or +256..."
                  autoComplete="username"
                  {...register('identifier')}
                />
              </div>
              {errors.identifier && <span className="form-error">{errors.identifier.message}</span>}
            </div>

            <div className="form-group" style={{ marginBottom: 10 }}>
              <label className="form-label" htmlFor="password">Password</label>
              <div className="input-wrapper">
                <Lock className="input-icon" size={17} />
                <input
                  id="password"
                  type={showPwd ? 'text' : 'password'}
                  className={`form-control${errors.password ? ' error' : ''}`}
                  style={{ paddingRight: 44 }}
                  placeholder="Your password"
                  autoComplete="current-password"
                  {...register('password')}
                />
                <button
                  type="button"
                  className="input-icon input-icon-right"
                  onClick={() => setShowPwd((v) => !v)}
                  tabIndex={-1}
                  aria-label="Toggle password visibility"
                >
                  {showPwd ? <EyeOff size={17} /> : <Eye size={17} />}
                </button>
              </div>
              {errors.password && <span className="form-error">{errors.password.message}</span>}
            </div>

            <div style={{ textAlign: 'right', marginBottom: 28 }}>
              <Link
                to="/auth/forgot-password"
                style={{ fontSize: '0.85rem', color: 'var(--color-primary)', fontWeight: 500 }}
              >
                Forgot password?
              </Link>
            </div>

            <button
              type="submit"
              className="btn btn-primary w-full btn-lg"
              disabled={isPending}
              id="login-submit"
            >
              {isPending ? <><Loader2 size={18} style={{ animation: 'spin 0.7s linear infinite' }} /> Signing in…</> : 'Sign In'}
            </button>
          </form>

          <div style={{ display: 'flex', alignItems: 'center', gap: 12, margin: '28px 0' }}>
            <div style={{ flex: 1, height: 1, background: 'var(--color-border)' }} />
            <span style={{ fontSize: '0.82rem', color: 'var(--color-text-faint)' }}>or</span>
            <div style={{ flex: 1, height: 1, background: 'var(--color-border)' }} />
          </div>

          <p style={{ textAlign: 'center', fontSize: '0.9rem' }}>
            Don't have an account?{' '}
            <Link to="/auth/register" style={{ color: 'var(--color-primary)', fontWeight: 600 }}>
              Sign up free
            </Link>
          </p>
        </div>
      </div>

      {/* Right — hero */}
      <div className="auth-hero">
        <div style={{ position: 'relative', zIndex: 1, textAlign: 'center', color: '#fff' }}>
          <div style={{ fontSize: '4rem', marginBottom: 16 }}>🏡</div>
          <h2 style={{ fontSize: '2.2rem', fontWeight: 800, letterSpacing: '-0.04em', marginBottom: 16, color: '#fff' }}>
            Find Your Perfect Space
          </h2>
          <p style={{ fontSize: '1.1rem', opacity: 0.8, maxWidth: 360, margin: '0 auto', lineHeight: 1.7, color: '#fff' }}>
            Browse thousands of properties for sale & rent, and premium lodgings — all in one place.
          </p>
          <div style={{ display: 'flex', justifyContent: 'center', gap: 24, marginTop: 48, flexWrap: 'wrap' }}>
            {[['10K+', 'Properties'], ['5K+', 'Lodgings'], ['50K+', 'Users']].map(([v, l]) => (
              <div key={l} style={{ textAlign: 'center' }}>
                <div style={{ fontSize: '2rem', fontWeight: 800, color: '#fff' }}>{v}</div>
                <div style={{ fontSize: '0.85rem', opacity: 0.7, color: '#fff' }}>{l}</div>
              </div>
            ))}
          </div>
        </div>
      </div>
    </div>
  );
}
