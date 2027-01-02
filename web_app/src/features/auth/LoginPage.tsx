import React from 'react';
import { useForm } from 'react-hook-form';
import { zodResolver } from '@hookform/resolvers/zod';
import { z } from 'zod';
import { Link, useNavigate, useSearchParams } from 'react-router-dom';
import { Mail, Lock, Eye, EyeOff, Loader2 } from 'lucide-react';
import { useMutation } from '@tanstack/react-query';
import { authApi } from '@/api/auth';
import { useAuthStore } from '@/store/authStore';
import { needsLoginCode } from '@/lib/loginCode';
import { returnPath } from '@/lib/returnPath';
import { extractApiError } from '@/lib/utils';
import OtpPage from './OtpPage';
import AuthLayout from './AuthLayout';
import toast from 'react-hot-toast';

const schema = z.object({
  identifier: z.string().min(1, 'Email or phone is required'),
  password: z.string().min(1, 'Password is required'),
});

type FormData = z.infer<typeof schema>;

export default function LoginPage() {
  const navigate = useNavigate();
  const [search] = useSearchParams();
  const from = returnPath(search.get('from'));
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
      navigate(from, { replace: true });
    },
    onError: (err, submitted) => {
      const msg = extractApiError(err);
      if (needsLoginCode(msg)) {
        setAwaitingCode(submitted);
        return;
      }
      if (msg.includes('OTP_VERIFICATION_REQUIRED')) {
        navigate('/auth/otp', {
          state: { identifier: submitted.identifier, purpose: 'registration', from },
        });
        return;
      }
      toast.error(msg);
    },
  });

  if (awaitingCode) return <OtpPage credentials={awaitingCode} onBack={() => setAwaitingCode(null)} />;

  return (
    <AuthLayout title="Find a place that feels right" text="Property for sale and rent, and places to stay, all in one place.">

          <h1 style={{ fontSize: '2.2rem', marginBottom: 6 }}>Welcome back</h1>
          <p style={{ marginBottom: 36 }}>Sign in to continue to DaBroker</p>

          <form onSubmit={handleSubmit((d) => login(d))} noValidate>
            <div className="form-group" style={{ marginBottom: 18 }}>
              <label className="form-label" htmlFor="identifier">Email or phone</label>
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
                 
                  placeholder="Your password"
                  autoComplete="current-password"
                  {...register('password')}
                />
                <button
                  type="button"
                  className="input-icon input-icon-right"
                  onClick={() => setShowPwd((v) => !v)}
                  aria-label={showPwd ? 'Hide password' : 'Show password'}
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
              {isPending ? <><Loader2 size={18} style={{ animation: 'spin 0.7s linear infinite' }} /> Signing in…</> : 'Sign in'}
            </button>
          </form>

          <div style={{ display: 'flex', alignItems: 'center', gap: 12, margin: '28px 0' }}>
            <div style={{ flex: 1, height: 1, background: 'var(--color-border)' }} />
            <span style={{ fontSize: '0.82rem', color: 'var(--color-text-faint)' }}>or</span>
            <div style={{ flex: 1, height: 1, background: 'var(--color-border)' }} />
          </div>

          <p style={{ textAlign: 'center', fontSize: '0.9rem' }}>
            Don't have an account?{' '}
            <Link to={from === '/' ? '/auth/register' : `/auth/register?${new URLSearchParams({ from })}`} style={{ color: 'var(--color-primary)', fontWeight: 600 }}>
              Sign up free
            </Link>
          </p>
    </AuthLayout>
  );
}
