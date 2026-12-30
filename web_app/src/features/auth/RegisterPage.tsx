import React from 'react';
import { useForm } from 'react-hook-form';
import { zodResolver } from '@hookform/resolvers/zod';
import { z } from 'zod';
import { Link, useNavigate } from 'react-router-dom';
import { User, Mail, Phone, Lock, Eye, EyeOff, Loader2 } from 'lucide-react';
import { useMutation } from '@tanstack/react-query';
import { authApi } from '@/api/auth';
import PolicyLinks, { usePolicies } from '@/components/safety/PolicyLinks';
import { extractApiError } from '@/lib/utils';
import toast from 'react-hot-toast';

const registrationRoles = ['buyer', 'seller', 'host', 'professional'] as const;
const roleLabels = { buyer: 'Property seeker', seller: 'Property owner or landlord', host: 'Accommodation owner', professional: 'Professional service provider' };

const schema = z.object({
  name: z.string().min(2, 'Name must be at least 2 characters'),
  email: z.string().trim().min(1, 'Email is required').email('Invalid email'),
  phone: z.string().trim().regex(/^\+?[0-9]{7,15}$/, 'Enter a phone number with 7 to 15 digits').optional().or(z.literal('')),
  country_code: z.string().regex(/^\+[0-9]{1,4}$/, 'Enter a dialing code such as +256').optional().or(z.literal('')),
  password: z.string().min(10, 'Password must be at least 10 characters'),
  password_confirmation: z.string().min(1, 'Please confirm your password'),
  preferred_role: z.enum(registrationRoles),
  agreed: z.boolean().refine((value) => value, 'Please agree to continue'),
}).refine((d) => d.password === d.password_confirmation, {
  message: 'Passwords do not match',
  path: ['password_confirmation'],
});

type FormData = z.infer<typeof schema>;

export default function RegisterPage() {
  const navigate = useNavigate();
  const policies = usePolicies();
  const [showPwd, setShowPwd] = React.useState(false);

  const { register, handleSubmit, formState: { errors } } = useForm<FormData>({
    resolver: zodResolver(schema),
    defaultValues: { preferred_role: 'buyer', country_code: '+256', agreed: false },
  });

  const { mutate: doRegister, isPending } = useMutation({
    mutationFn: ({ agreed: _agreed, ...data }: FormData) =>
      // Without the version, the server asks again before the first post.
      authApi.register({ ...data, accepted_policy_version: policies.data?.version }).then((r) => r.data),
    onSuccess: (result, vars) => {
      if (result.data.status === 'active') {
        toast.success('Account created. You can now sign in.');
        navigate('/auth/login');
        return;
      }
      const identifier = result.data.email ?? vars.email;
      toast.success('Account created! Check your email for the verification code.');
      navigate('/auth/otp', { state: { identifier, purpose: 'registration' } });
    },
    onError: (err) => toast.error(extractApiError(err)),
  });

  return (
    <div className="auth-layout">
      <div className="auth-panel">
        <div className="auth-card page-enter">
          <Link to="/" style={{ display: 'inline-flex', alignItems: 'center', gap: 6, marginBottom: 32, fontSize: '1.3rem', fontWeight: 800, letterSpacing: '-0.04em', color: 'var(--color-text)' }}>
            Da<span style={{ color: 'var(--color-primary)' }}>Broker</span>
          </Link>

          <h1 style={{ fontSize: '1.8rem', marginBottom: 6 }}>Create account</h1>
          <p style={{ marginBottom: 32 }}>Save places you like, message owners and book stays</p>

          <form onSubmit={handleSubmit((d) => doRegister(d))} noValidate>
            {/* Name */}
            <div className="form-group" style={{ marginBottom: 16 }}>
              <label className="form-label" htmlFor="reg-name">Full Name</label>
              <div className="input-wrapper">
                <User className="input-icon" size={17} />
                <input id="reg-name" className={`form-control${errors.name ? ' error' : ''}`} placeholder="John Doe" {...register('name')} />
              </div>
              {errors.name && <span className="form-error">{errors.name.message}</span>}
            </div>

            {/* Email */}
            <div className="form-group" style={{ marginBottom: 16 }}>
              <label className="form-label" htmlFor="reg-email">Email</label>
              <div className="input-wrapper">
                <Mail className="input-icon" size={17} />
                <input id="reg-email" type="email" className={`form-control${errors.email ? ' error' : ''}`} placeholder="you@email.com" autoComplete="email" required {...register('email')} />
              </div>
              {errors.email && <span className="form-error">{errors.email.message}</span>}
            </div>

            {/* Phone */}
            <div className="form-group" style={{ marginBottom: 16 }}>
              <label className="form-label" htmlFor="reg-phone">Phone (optional)</label>
              <div className="input-wrapper">
                <Phone className="input-icon" size={17} />
                <input id="reg-phone" type="tel" className="form-control" placeholder="+256700000000" autoComplete="tel" {...register('phone')} />
              </div>
              {errors.phone && <span className="form-error">{errors.phone.message}</span>}
            </div>

            <div className="form-group" style={{ marginBottom: 16 }}>
              <label className="form-label" htmlFor="reg-country-code">Country dialing code</label>
              <input id="reg-country-code" className="form-control" inputMode="tel" {...register('country_code')} />
              {errors.country_code && <span className="form-error">{errors.country_code.message}</span>}
            </div>

            {/* Role */}
            <div className="form-group" style={{ marginBottom: 16 }}>
              <label className="form-label">I am a…</label>
              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(2, 1fr)', gap: 8 }}>
                {registrationRoles.map((role) => (
                  <label
                    key={role}
                    style={{
                      display: 'flex', flexDirection: 'column', alignItems: 'center',
                      gap: 4, padding: '10px 8px', borderRadius: 'var(--radius-md)',
                      border: '1.5px solid var(--color-border)', cursor: 'pointer',
                      fontSize: '0.85rem', fontWeight: 500, transition: 'var(--transition-fast)',
                    }}
                  >
                    <input type="radio" value={role} {...register('preferred_role')} />
                    <span>{roleLabels[role]}</span>
                  </label>
                ))}
              </div>
            </div>

            {/* Password */}
            <div className="form-group" style={{ marginBottom: 16 }}>
              <label className="form-label" htmlFor="reg-pwd">Password</label>
              <div className="input-wrapper">
                <Lock className="input-icon" size={17} />
                <input id="reg-pwd" type={showPwd ? 'text' : 'password'} className={`form-control${errors.password ? ' error' : ''}`} style={{ paddingRight: 44 }} placeholder="Min 10 characters" autoComplete="new-password" {...register('password')} />
                <button type="button" className="input-icon input-icon-right" onClick={() => setShowPwd((v) => !v)} tabIndex={-1} aria-label="Toggle">
                  {showPwd ? <EyeOff size={17} /> : <Eye size={17} />}
                </button>
              </div>
              {errors.password && <span className="form-error">{errors.password.message}</span>}
            </div>

            {/* Confirm password */}
            <div className="form-group" style={{ marginBottom: 28 }}>
              <label className="form-label" htmlFor="reg-confirm">Confirm Password</label>
              <div className="input-wrapper">
                <Lock className="input-icon" size={17} />
                <input id="reg-confirm" type="password" className={`form-control${errors.password_confirmation ? ' error' : ''}`} placeholder="Repeat password" autoComplete="new-password" {...register('password_confirmation')} />
              </div>
              {errors.password_confirmation && <span className="form-error">{errors.password_confirmation.message}</span>}
            </div>

            <div className="form-group" style={{ marginBottom: 20 }}>
              <label style={{ display: 'flex', gap: 10, alignItems: 'flex-start' }}>
                <input type="checkbox" style={{ marginTop: 4 }} {...register('agreed')} />
                <span>I am 18 or older and I agree to the Terms of Service and Community Guidelines, and have read the Privacy Policy.</span>
              </label>
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 12, fontSize: '0.85rem' }}><PolicyLinks /></div>
              {errors.agreed && <span className="form-error">{errors.agreed.message}</span>}
            </div>

            <button type="submit" className="btn btn-primary w-full btn-lg" disabled={isPending} id="register-submit">
              {isPending ? <><Loader2 size={18} style={{ animation: 'spin 0.7s linear infinite' }} /> Creating account…</> : 'Create Account'}
            </button>
          </form>

          <p style={{ textAlign: 'center', fontSize: '0.9rem', marginTop: 24 }}>
            Already have an account?{' '}
            <Link to="/auth/login" style={{ color: 'var(--color-primary)', fontWeight: 600 }}>Sign in</Link>
          </p>
        </div>
      </div>

      <div className="auth-hero">
        <div style={{ position: 'relative', zIndex: 1, textAlign: 'center', color: '#fff' }}>
          <div style={{ fontSize: '4rem', marginBottom: 16 }}>🌍</div>
          <h2 style={{ fontSize: '2rem', fontWeight: 800, letterSpacing: '-0.04em', marginBottom: 16, color: '#fff' }}>
            Join DaBroker Today
          </h2>
          <p style={{ opacity: 0.8, maxWidth: 320, margin: '0 auto', lineHeight: 1.7, color: '#fff' }}>
            List your property, find your dream home, or host guests in your space. All for free.
          </p>
        </div>
      </div>
    </div>
  );
}
