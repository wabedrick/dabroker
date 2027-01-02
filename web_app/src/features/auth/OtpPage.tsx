import React from 'react';
import { Link, Navigate, useLocation, useNavigate, useSearchParams } from 'react-router-dom';
import { useMutation } from '@tanstack/react-query';
import { Loader2, RefreshCw } from 'lucide-react';
import { authApi } from '@/api/auth';
import { requestLoginCode } from '@/lib/loginCode';
import { returnPath, signInPath } from '@/lib/returnPath';
import { extractApiError } from '@/lib/utils';
import { useAuthStore } from '@/store/authStore';
import type { LoginRequest } from '@/types';
import AuthLayout from './AuthLayout';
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
  const [search] = useSearchParams();
  const { identifier = '', purpose = 'registration' } = credentials ?? location.state ?? {};
  const from = returnPath(credentials ? search.get('from') : location.state?.from);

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
        navigate(from, { replace: true });
        return;
      }
      toast.success('Verified. You can now sign in.');
      navigate(signInPath(from), { replace: true });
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
    const digits = value.replace(/\D/g, '');
    // A phone keyboard or password manager may fill in the whole code at once.
    if (digits.length > 1) { fill(digits); return; }
    if (value && !digits) return;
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
    fill(e.clipboardData.getData('text').replace(/\D/g, ''));
  }

  function fill(digits: string) {
    const text = digits.slice(0, 6);
    const next = Array.from({ length: 6 }, (_, i) => text[i] ?? '');
    setOtp(next);
    inputsRef.current[Math.min(text.length, 5)]?.focus();
  }

  React.useEffect(() => {
    if (code.length === 6) verify();
  }, [code, verify]);

  if (!identifier || !['registration', 'login'].includes(purpose)) return <Navigate to="/auth/login" replace />;

  return (
    <AuthLayout title="Keeping your account safe" text={credentials ? 'Administrator accounts need an emailed code as well as a password.' : 'Verify your email to activate your account.'}>
          <h1 style={{ fontSize: '2.2rem', marginBottom: 8 }}>{credentials ? 'Enter your sign-in code' : 'Verify your email'}</h1>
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
          <div className="code-boxes">
            {otp.map((digit, i) => (
              <input
                key={i}
                ref={(el) => { inputsRef.current[i] = el; }}
                id={`otp-${i}`}
                type="text"
                aria-label={`Digit ${i + 1}`}
                autoComplete={i === 0 ? 'one-time-code' : 'off'}
                inputMode="numeric"
                readOnly={isPending || isResending}
                maxLength={i === 0 ? 6 : 1}
                value={digit}
                onChange={(e) => handleChange(i, e.target.value)}
                onKeyDown={(e) => handleKeyDown(i, e)}
                onPaste={handlePaste}
              />
            ))}
          </div>

          <button
            className="btn btn-primary w-full btn-lg"
            onClick={() => verify()}
            disabled={isPending || isResending || code.length < 6}
            id="otp-verify"
          >
            {isPending ? <><Loader2 size={18} style={{ animation: 'spin 0.7s linear infinite' }} /> Verifying…</> : 'Verify code'}
          </button>

          <button
            className="btn btn-ghost w-full"
            style={{ marginTop: 14 }}
            onClick={() => resend()}
            disabled={isPending || isResending}
            id="otp-resend"
          >
            <RefreshCw size={16} /> {isResending ? 'Sending…' : 'Resend code'}
          </button>

          <p style={{ marginTop: 24, fontSize: '0.85rem', color: 'var(--color-text-faint)' }}>
            <Link to={signInPath(from)} onClick={onBack} style={{ color: 'var(--color-primary)' }}>Back to sign in</Link>
          </p>
    </AuthLayout>
  );
}
