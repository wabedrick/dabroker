import React from 'react';
import { useForm } from 'react-hook-form';
import { Navigate, useLocation, useNavigate } from 'react-router-dom';
import { Lock, Eye, EyeOff, Loader2 } from 'lucide-react';
import { useMutation } from '@tanstack/react-query';
import { authApi } from '@/api/auth';
import { extractApiError } from '@/lib/utils';
import AuthLayout from './AuthLayout';
import toast from 'react-hot-toast';
import { useAuthStore } from '@/store/authStore';

type FormData = { otp: string; password: string; password_confirmation: string };

export default function ResetPasswordPage() {
  const navigate = useNavigate();
  const location = useLocation();
  const { identifier = '' } = (location.state as { identifier?: string }) ?? {};
  const [showPwd, setShowPwd] = React.useState(false);
  const signedIn = useAuthStore((s) => s.user !== null);

  const { register, handleSubmit, formState: { errors } } = useForm<FormData>();

  const { mutate, isPending } = useMutation({
    mutationFn: (data: FormData) =>
      authApi.resetPassword({ identifier, ...data }).then((r) => r.data),
    onSuccess: () => {
      toast.success(signedIn ? 'Password reset.' : 'Password reset! Please sign in.');
      navigate(signedIn ? '/profile' : '/auth/login', { replace: true });
    },
    onError: (err) => toast.error(extractApiError(err)),
  });

  if (!identifier) return <Navigate to="/auth/forgot-password" replace />;

  return (
    <AuthLayout title="Almost there" text="Choose a password you do not use anywhere else.">
          <h1 style={{ fontSize: '2.2rem', marginBottom: 8 }}>Reset Password</h1>
          <p style={{ marginBottom: 32 }}>Enter the code we sent and your new password.</p>

          <form onSubmit={handleSubmit((d) => mutate(d))} noValidate>
            <div className="form-group" style={{ marginBottom: 16 }}>
              <label className="form-label" htmlFor="rp-otp">Reset Code</label>
              <input id="rp-otp" className={`form-control${errors.otp ? ' error' : ''}`} placeholder="6-digit code" autoComplete="one-time-code" inputMode="numeric" maxLength={6} {...register('otp', { required: 'Code is required', pattern: { value: /^\d{6}$/, message: 'Enter the six-digit code.' } })} />
              {errors.otp && <span className="form-error">{errors.otp.message}</span>}
            </div>

            <div className="form-group" style={{ marginBottom: 16 }}>
              <label className="form-label" htmlFor="rp-pwd">New Password</label>
              <div className="input-wrapper">
                <Lock className="input-icon" size={17} />
                <input id="rp-pwd" type={showPwd ? 'text' : 'password'} className={`form-control${errors.password ? ' error' : ''}`} placeholder="Min 10 characters" autoComplete="new-password" {...register('password', { required: 'Required', minLength: { value: 10, message: 'Min 10 characters' } })} />
                <button type="button" className="input-icon input-icon-right" onClick={() => setShowPwd((v) => !v)} aria-label={showPwd ? 'Hide password' : 'Show password'}>
                  {showPwd ? <EyeOff size={17} /> : <Eye size={17} />}
                </button>
              </div>
              {errors.password && <span className="form-error">{errors.password.message}</span>}
            </div>

            <div className="form-group" style={{ marginBottom: 28 }}>
              <label className="form-label" htmlFor="rp-confirm">Confirm Password</label>
              <div className="input-wrapper">
                <Lock className="input-icon" size={17} />
                <input id="rp-confirm" type="password" className={`form-control${errors.password_confirmation ? ' error' : ''}`} placeholder="Repeat password" autoComplete="new-password" {...register('password_confirmation', { required: 'Required', validate: (value, form) => value === form.password || 'Passwords must match.' })} />
              </div>
              {errors.password_confirmation && <span className="form-error">{errors.password_confirmation.message}</span>}
            </div>

            <button type="submit" className="btn btn-primary w-full btn-lg" disabled={isPending} id="rp-submit">
              {isPending ? <><Loader2 size={18} style={{ animation: 'spin 0.7s linear infinite' }} /> Resetting…</> : 'Reset Password'}
            </button>
          </form>
    </AuthLayout>
  );
}
