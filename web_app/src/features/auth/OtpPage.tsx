import React from 'react';
import { Link, Navigate, useLocation, useNavigate } from 'react-router-dom';
import { useMutation } from '@tanstack/react-query';
import { Loader2, RefreshCw } from 'lucide-react';
import { authApi } from '@/api/auth';
import { requestLoginCode } from '@/lib/loginCode';
import { extractApiError } from '@/lib/utils';
import { useAuthStore } from '@/store/authStore';
import type { LoginRequest } from '@/types';
import toast from 'react-hot-toast';

interface OtpPageProps {
  /** Set while an administrator signs in: the code then completes the sign-in. */
  credentials?: LoginRequest;
  onBack?: () => void;
}

export default function OtpPage({ credentials, onBack }: OtpPageProps) {
  const location = useLocation();
  const navigate = useNavigate();
  const setAuth = useAuthStore((s) => s.setAuth);
  const { identifier = '', purpose = 'registration' } = credentials ?? location.state ?? {};

  const [otp, setOtp] = React.useState(['', '', '', '', '', '']);
  const [trustDevice, setTrustDevice] = React.useState(false);
  const inputsRef = React.useRef<(HTMLInputElement | null)[]>([]);

  const code = otp.join('');

  const { mutate: verify, isPending } = useMutation({
    mutationFn: async () => {
      if (credentials) return (await authApi.login({ ...credentials, otp: code, trust_device: trustDevice })).data.data.user;
      await authApi.verifyOtp({ identifier, otp: code, purpose });
      return null;
    },
    onSuccess: (user) => {
      if (user) {
        setAuth(user);
        toast.success(`Welcome back, ${user.name.split(' ')[0]}!`);
        navigate('/', { replace: true });
        return;
      }
      toast.success('Verified. You can now sign in.');
      navigate('/auth/login', { replace: true });
    },
    onError: (err) => toast.error(extractApiError(err)),
  });

  const { mutate: resend, isPending: isResending } = useMutation({
    mutationFn: async () => {
      if (credentials) await requestLoginCode(() => authApi.login(credentials), extractApiError);
      else await authApi.resendOtp(identifier, purpose);
    },
    onSuccess: () => {
      setOtp(['', '', '', '', '', '']);
      inputsRef.current[0]?.focus();
      toast.success('Code sent! Check your email.');
    },
    onError: (err) => toast.error(extractApiError(err)),
  });

  function handleChange(index: number, value: string) {
    if (!/^\d?$/.test(value)) return;
    const next = [...otp];
    next[index] = value;
    setOtp(next);
    if (value && index < 5) inputsRef.current[index + 1]?.focus();
  }

  function handleKeyDown(index: number, e: React.KeyboardEvent) {
    if (e.key === 'Backspace' && !otp[index] && index > 0) {
      inputsRef.current[index - 1]?.focus();
    }
  }

  function handlePaste(e: React.ClipboardEvent) {
    e.preventDefault();
    const text = e.clipboardData.getData('text').replace(/\D/g, '').slice(0, 6);
    const next = Array.from({ length: 6 }, (_, i) => text[i] ?? '');
    setOtp(next);
    inputsRef.current[Math.min(text.length, 5)]?.focus();
  }

  React.useEffect(() => {
    if (code.length === 6) verify();
  }, [code, verify]);

  if (!identifier || !['registration', 'login'].includes(purpose)) return <Navigate to="/auth/login" replace />;

  return (
    <div className="auth-layout">
      <div className="auth-panel">
        <div className="auth-card page-enter" style={{ textAlign: 'center' }}>
          <Link to="/" style={{ display: 'inline-flex', alignItems: 'center', gap: 6, marginBottom: 40, fontSize: '1.3rem', fontWeight: 800, letterSpacing: '-0.04em', color: 'var(--color-text)' }}>
            Da<span style={{ color: 'var(--color-primary)' }}>Broker</span>
          </Link>

          <div style={{ fontSize: '3rem', marginBottom: 16 }}>🔐</div>
          <h1 style={{ fontSize: '1.8rem', marginBottom: 8 }}>{credentials ? 'Enter your sign-in code' : 'Verify your email'}</h1>
          <p style={{ marginBottom: 36 }}>
            Enter the 6-digit code emailed to {identifier.includes('@') ? <strong style={{ color: 'var(--color-text)' }}>{identifier}</strong> : 'the email address associated with your account'}. Check your inbox and spam folder, or use Resend below to request a new code.
          </p>

          {/* Above the boxes, because the sixth digit submits the code. */}
          {credentials && (
            <label htmlFor="trust-device" style={{ display: 'flex', gap: 10, alignItems: 'flex-start', textAlign: 'left', marginBottom: 24, cursor: 'pointer' }}>
              <input id="trust-device" type="checkbox" checked={trustDevice} disabled={isPending}
                onChange={(e) => setTrustDevice(e.target.checked)} style={{ width: 18, height: 18, marginTop: 3 }} />
              <span>
                Trust this device for 7 days
                <span style={{ display: 'block', fontSize: '0.85rem', color: 'var(--color-text-muted)' }}>
                  You will only need your password here. Do not choose this on a shared computer.
                </span>
              </span>
            </label>
          )}

          {/* OTP boxes */}
          <div style={{ display: 'flex', gap: 12, justifyContent: 'center', marginBottom: 32 }}>
            {otp.map((digit, i) => (
              <input
                key={i}
                ref={(el) => { inputsRef.current[i] = el; }}
                id={`otp-${i}`}
                type="text"
                inputMode="numeric"
                readOnly={isPending || isResending}
                maxLength={1}
                value={digit}
                onChange={(e) => handleChange(i, e.target.value)}
                onKeyDown={(e) => handleKeyDown(i, e)}
                onPaste={handlePaste}
                style={{
                  width: 52, height: 60,
                  textAlign: 'center',
                  fontSize: '1.5rem',
                  fontWeight: 700,
                  background: 'var(--color-surface-2)',
                  border: `2px solid ${digit ? 'var(--color-primary)' : 'var(--color-border)'}`,
                  borderRadius: 'var(--radius-md)',
                  color: 'var(--color-text)',
                  outline: 'none',
                  transition: 'border-color 0.15s ease',
                }}
              />
            ))}
          </div>

          <button
            className="btn btn-primary w-full btn-lg"
            onClick={() => verify()}
            disabled={isPending || isResending || code.length < 6}
            id="otp-verify"
          >
            {isPending ? <><Loader2 size={18} style={{ animation: 'spin 0.7s linear infinite' }} /> Verifying…</> : 'Verify Code'}
          </button>

          <button
            className="btn btn-ghost w-full"
            style={{ marginTop: 14 }}
            onClick={() => resend()}
            disabled={isPending || isResending}
            id="otp-resend"
          >
            <RefreshCw size={16} /> {isResending ? 'Sending…' : 'Resend Code'}
          </button>

          <p style={{ marginTop: 24, fontSize: '0.85rem', color: 'var(--color-text-faint)' }}>
            <Link to="/auth/login" onClick={onBack} style={{ color: 'var(--color-primary)' }}>← Back to sign in</Link>
          </p>
        </div>
      </div>

      <div className="auth-hero">
        <div style={{ position: 'relative', zIndex: 1, textAlign: 'center', color: '#fff' }}>
          <div style={{ fontSize: '4rem', marginBottom: 16 }}>🔒</div>
          <h2 style={{ fontSize: '2rem', fontWeight: 800, color: '#fff' }}>Secure Verification</h2>
          <p style={{ opacity: 0.8, maxWidth: 300, margin: '16px auto 0', lineHeight: 1.7, color: '#fff' }}>
            {credentials ? 'Administrator accounts need an emailed code as well as a password.' : 'Verify your email to activate your account.'}
          </p>
        </div>
      </div>
    </div>
  );
}
