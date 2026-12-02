import React from 'react';
import { useNavigate } from 'react-router-dom';
import { useForm } from 'react-hook-form';
import { useMutation } from '@tanstack/react-query';
import { ArrowLeft, Loader2 } from 'lucide-react';
import { useAuthStore } from '@/store/authStore';
import { authApi } from '@/api/auth';
import { extractApiError } from '@/lib/utils';
import toast from 'react-hot-toast';

type FormData = { name: string; email?: string; phone?: string; password?: string; password_confirmation?: string };

export default function EditProfilePage() {
  const navigate = useNavigate();
  const { user, setUser } = useAuthStore();

  const { register, handleSubmit, formState: { errors, isDirty } } = useForm<FormData>({
    defaultValues: { name: user?.name ?? '', email: user?.email ?? '', phone: user?.phone ?? '' },
  });

  const { mutate, isPending } = useMutation({
    mutationFn: (data: FormData) => authApi.updateProfile(data).then((r) => r.data),
    onSuccess: (updated) => {
      setUser(updated);
      toast.success('Profile updated!');
      navigate('/profile');
    },
    onError: (err) => toast.error(extractApiError(err)),
  });

  if (!user) return null;

  return (
    <div className="page-content page-enter">
      <div className="container" style={{ maxWidth: 560 }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '24px 0 20px' }}>
          <button className="icon-btn" onClick={() => navigate(-1)}><ArrowLeft size={18} /></button>
          <h1 style={{ fontSize: '1.5rem' }}>Edit Profile</h1>
        </div>

        <div className="card" style={{ padding: 28 }}>
          <form onSubmit={handleSubmit((d) => mutate(d))} noValidate>
            <div style={{ display: 'flex', flexDirection: 'column', gap: 18 }}>
              <div className="form-group">
                <label className="form-label" htmlFor="ep-name">Full Name</label>
                <input id="ep-name" className={`form-control${errors.name ? ' error' : ''}`} {...register('name', { required: 'Name is required' })} />
                {errors.name && <span className="form-error">{errors.name.message}</span>}
              </div>

              <div className="form-group">
                <label className="form-label" htmlFor="ep-email">Email</label>
                <input id="ep-email" type="email" className="form-control" {...register('email')} />
              </div>

              <div className="form-group">
                <label className="form-label" htmlFor="ep-phone">Phone</label>
                <input id="ep-phone" type="tel" className="form-control" placeholder="+256..." {...register('phone')} />
              </div>

              <div style={{ borderTop: '1px solid var(--color-border)', paddingTop: 18 }}>
                <p style={{ fontSize: '0.85rem', color: 'var(--color-text-muted)', marginBottom: 16 }}>Change password (leave blank to keep current)</p>
                <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
                  <div className="form-group">
                    <label className="form-label" htmlFor="ep-pwd">New Password</label>
                    <input id="ep-pwd" type="password" className="form-control" placeholder="Min 8 characters" autoComplete="new-password" {...register('password')} />
                  </div>
                  <div className="form-group">
                    <label className="form-label" htmlFor="ep-confirm">Confirm New Password</label>
                    <input id="ep-confirm" type="password" className="form-control" placeholder="Repeat new password" autoComplete="new-password" {...register('password_confirmation')} />
                  </div>
                </div>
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
