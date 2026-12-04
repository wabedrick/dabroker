import { Link, useNavigate } from 'react-router-dom';
import { useForm } from 'react-hook-form';
import { useMutation } from '@tanstack/react-query';
import { ArrowLeft, Loader2 } from 'lucide-react';
import { useAuthStore } from '@/store/authStore';
import { authApi } from '@/api/auth';
import { extractApiError } from '@/lib/utils';
import toast from 'react-hot-toast';
import type { ProfileUpdate } from '@/types';
import { profileChanges, type ProfileFields } from './profileChanges';

export default function EditProfilePage() {
  const navigate = useNavigate();
  const { user, setUser } = useAuthStore();

  const canEditEmail = user?.roles.includes('super_admin') ?? false;
  const { register, handleSubmit, setError, formState: { errors, isDirty, defaultValues } } = useForm<ProfileFields>({
    defaultValues: { name: user?.name ?? '', email: user?.email ?? '', phone: user?.phone ?? '' },
  });

  const { mutate, isPending } = useMutation({
    mutationFn: (data: ProfileUpdate) => authApi.updateProfile(data).then((r) => r.data),
    onSuccess: (updated) => {
      setUser(updated);
      toast.success('Profile updated!');
      navigate('/profile');
    },
    onError: (err) => toast.error(extractApiError(err)),
  });

  if (!user) return null;

  function save(values: ProfileFields) {
    const result = profileChanges(values, defaultValues ?? {}, canEditEmail);
    const invalid = Object.keys(result.errors) as (keyof ProfileFields)[];
    if (invalid.length) {
      for (const field of invalid) {
        setError(field, { message: result.errors[field] }, { shouldFocus: field === invalid[0] });
      }
      return;
    }
    if (Object.keys(result.changes).length) mutate(result.changes);
    else navigate('/profile');
  }

  return (
    <div className="page-content page-enter">
      <div className="container" style={{ maxWidth: 560 }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '24px 0 20px' }}>
          <button className="icon-btn" onClick={() => navigate(-1)}><ArrowLeft size={18} /></button>
          <h1 style={{ fontSize: '1.5rem' }}>Edit Profile</h1>
        </div>

        <div className="card" style={{ padding: 28 }}>
          <form onSubmit={handleSubmit(save)} noValidate>
            <div style={{ display: 'flex', flexDirection: 'column', gap: 18 }}>
              <div className="form-group">
                <label className="form-label" htmlFor="ep-name">Full Name</label>
                <input id="ep-name" className={`form-control${errors.name ? ' error' : ''}`} aria-invalid={!!errors.name} {...register('name')} />
                {errors.name && <span className="form-error">{errors.name.message}</span>}
              </div>

              <div className="form-group">
                <label className="form-label" htmlFor="ep-email">Email</label>
                <input id="ep-email" type="email" className={`form-control${errors.email ? ' error' : ''}`} readOnly={!canEditEmail} aria-invalid={!!errors.email} {...register('email')} />
                {!canEditEmail && <small>Only the main admin can change email addresses.</small>}
                {errors.email && <span className="form-error">{errors.email.message}</span>}
              </div>

              <div className="form-group">
                <label className="form-label" htmlFor="ep-phone">Phone</label>
                <input id="ep-phone" type="tel" className={`form-control${errors.phone ? ' error' : ''}`} placeholder="+256..." aria-invalid={!!errors.phone} {...register('phone')} />
                {errors.phone && <span className="form-error">{errors.phone.message}</span>}
              </div>

              <div style={{ borderTop: '1px solid var(--color-border)', paddingTop: 18 }}>
                <Link to="/auth/forgot-password">Reset password</Link>
              </div>

              <div style={{ display: 'flex', gap: 10, paddingTop: 4 }}>
                <button type="button" className="btn btn-ghost" onClick={() => navigate('/profile')}>Cancel</button>
                <button type="submit" className="btn btn-primary" style={{ flex: 1 }} disabled={isPending || !isDirty} id="save-profile">
                  {isPending ? <><Loader2 size={16} style={{ animation: 'spin 0.7s linear infinite' }} /> Saving…</> : 'Save Changes'}
                </button>
              </div>
            </div>
          </form>
        </div>
      </div>
    </div>
  );
}
