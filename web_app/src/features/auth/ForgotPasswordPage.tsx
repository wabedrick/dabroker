import { useForm } from 'react-hook-form';
import { Link, useNavigate } from 'react-router-dom';
import { Mail, Loader2 } from 'lucide-react';
import { useMutation } from '@tanstack/react-query';
import { authApi } from '@/api/auth';
import { extractApiError } from '@/lib/utils';
import toast from 'react-hot-toast';
import { useAuthStore } from '@/store/authStore';

export default function ForgotPasswordPage() {
  const navigate = useNavigate();
  const user = useAuthStore((s) => s.user);
  const { register, handleSubmit, formState: { errors } } = useForm<{ identifier: string }>({
    defaultValues: { identifier: user?.email || user?.phone || '' },
  });

  const { mutate, isPending } = useMutation({
    mutationFn: (d: { identifier: string }) => authApi.forgotPassword(d.identifier).then((r) => r.data),
    onSuccess: (_, submitted) => {
      toast.success('Reset code sent!');
      navigate('/auth/reset-password', { state: { identifier: submitted.identifier } });
    },
    onError: (err) => toast.error(extractApiError(err)),
  });

  return (
    <div className="auth-layout">
      <div className="auth-panel">
        <div className="auth-card page-enter">
          <Link to="/" style={{ display: 'inline-flex', alignItems: 'center', gap: 6, marginBottom: 40, fontSize: '1.3rem', fontWeight: 800, color: 'var(--color-text)' }}>
            Da<span style={{ color: 'var(--color-primary)' }}>Broker</span>
          </Link>
          <div style={{ fontSize: '3rem', marginBottom: 12, textAlign: 'center' }}>🔑</div>
          <h1 style={{ fontSize: '1.8rem', marginBottom: 8 }}>Forgot password?</h1>
          <p style={{ marginBottom: 36 }}>Enter your email or phone and we'll send a reset code.</p>

          <form onSubmit={handleSubmit((d) => mutate(d))} noValidate>
            <div className="form-group" style={{ marginBottom: 24 }}>
              <label className="form-label" htmlFor="fp-id">Email or Phone</label>
              <div className="input-wrapper">
                <Mail className="input-icon" size={17} />
                <input
                  id="fp-id"
                  className={`form-control${errors.identifier ? ' error' : ''}`}
                  placeholder="you@email.com or +256..."
                  {...register('identifier', { required: 'This field is required' })}
                />
              </div>
              {errors.identifier && <span className="form-error">{errors.identifier.message}</span>}
            </div>
            <button type="submit" className="btn btn-primary w-full btn-lg" disabled={isPending} id="fp-submit">
              {isPending ? <><Loader2 size={18} style={{ animation: 'spin 0.7s linear infinite' }} /> Sending…</> : 'Send Reset Code'}
            </button>
          </form>

          <p style={{ textAlign: 'center', marginTop: 24, fontSize: '0.9rem' }}>
            <Link to={user ? '/profile' : '/auth/login'} style={{ color: 'var(--color-primary)', fontWeight: 600 }}>
              {user ? '← Back to profile' : '← Back to sign in'}
            </Link>
          </p>
        </div>
      </div>
      <div className="auth-hero">
        <div style={{ position: 'relative', zIndex: 1, textAlign: 'center', color: '#fff' }}>
          <div style={{ fontSize: '4rem', marginBottom: 16 }}>📧</div>
          <h2 style={{ fontSize: '2rem', fontWeight: 800, color: '#fff' }}>Password Recovery</h2>
          <p style={{ opacity: 0.8, maxWidth: 300, margin: '16px auto 0', lineHeight: 1.7, color: '#fff' }}>
            We'll send a verification code to your account email to reset your password securely.
          </p>
        </div>
      </div>
    </div>
  );
}
