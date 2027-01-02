import React from 'react';
import { useMutation, useQuery } from '@tanstack/react-query';
import { Link } from 'react-router-dom';
import {
  Ban, Bell, CalendarDays, Camera, ClipboardList, Edit, FileText, Gavel, Heart, Home, Hotel, LayoutDashboard, LifeBuoy, LogOut,
  MessageSquare, Moon, Plus, Shield, ShieldCheck, Trash2, Users, Wallet,
} from 'lucide-react';
import toast from 'react-hot-toast';
import { authApi } from '@/api/auth';
import { usePolicies } from '@/components/safety/PolicyLinks';
import Avatar from '@/components/ui/Avatar';
import { MenuButton, MenuGroup, MenuLink } from '@/components/ui/Menu';
import { useCounters, useSignOut } from '@/lib/session';
import { capitalize, extractApiError } from '@/lib/utils';
import { useAuthStore } from '@/store/authStore';
import { useThemeStore } from '@/store/themeStore';

const roleNames: Record<string, string> = { buyer: 'Buyer', seller: 'Property owner', host: 'Accommodation owner', professional: 'Professional', admin: 'Administrator', super_admin: 'Main administrator' };

export default function ProfilePage() {
  const { user, isAdmin, isOwner, isHost, setUser } = useAuthStore();
  const { theme, setTheme } = useThemeStore();
  const { data: policies } = usePolicies();
  const counters = useCounters();
  const signOut = useSignOut();
  const photo = React.useRef<HTMLInputElement>(null);

  const profile = useQuery({ queryKey: ['me'], queryFn: () => authApi.me().then(({ data }) => { setUser(data); return data; }) });
  const failed = { onError: (error: unknown) => { toast.error(extractApiError(error)); } };
  const addRole = useMutation({ mutationFn: authApi.addCapability, onSuccess: () => profile.refetch(), ...failed });
  const upload = useMutation({ mutationFn: authApi.updatePhoto, onSuccess: () => { toast.success('Profile photo updated.'); void profile.refetch(); }, ...failed });
  const removePhoto = useMutation({ mutationFn: authApi.removePhoto, onSuccess: () => { toast.success('Profile photo removed.'); void profile.refetch(); }, ...failed });
  if (!user) return null;

  const staff = isAdmin();
  const has = (role: string) => user.roles.includes(role);
  const messages = (counters?.unread_inquiries ?? 0) + (counters?.buyer_unread_inquiries ?? 0);

  function choosePhoto(event: React.ChangeEvent<HTMLInputElement>) {
    const file = event.target.files?.[0];
    event.target.value = '';
    if (!file) return;
    if (!['image/jpeg', 'image/png', 'image/webp'].includes(file.type)) { toast.error('Choose a JPG, PNG or WebP photo.'); return; }
    upload.mutate(file);
  }

  return (
    <div className="page-content page-enter"><div className="container medium">
      <section className="card pad person profile-head" style={{ marginBottom: 28, flexWrap: 'wrap' }}>
        <div className="profile-photo">
          <Avatar name={user.name} src={user.avatar} size="xl" />
          <button type="button" className="icon-btn" aria-label="Change profile photo" disabled={upload.isPending} onClick={() => photo.current?.click()}><Camera size={17} /></button>
          <input ref={photo} type="file" accept="image/jpeg,image/png,image/webp" hidden onChange={choosePhoto} />
        </div>
        <div>
          <h1 style={{ fontSize: '1.9rem' }}>{user.name}</h1>
          <p className="muted" style={{ overflowWrap: 'anywhere' }}>{user.email ?? user.phone}</p>
          <div className="row" style={{ gap: 6, marginTop: 8 }}>{user.roles.map((role) => <span key={role} className="badge badge-primary">{roleNames[role] ?? capitalize(role)}</span>)}</div>
        </div>
        <div className="row" style={{ flex: 'none' }}>
          <Link to="/profile/edit" id="edit-profile" className="btn btn-secondary btn-sm"><Edit size={16} /> Edit profile</Link>
          {user.avatar && <button type="button" className="btn btn-ghost btn-sm" disabled={removePhoto.isPending} onClick={() => { if (confirm('Remove your profile photo?')) removePhoto.mutate(); }}>Remove photo</button>}
        </div>
      </section>

      <div className="menu-columns">
        {staff && <MenuGroup title="Administration"><MenuLink icon={Shield} label="Administration" note="Listings, people, reports and payouts" to="/admin" /></MenuGroup>}
        <MenuGroup title="Activity">
          <MenuLink icon={CalendarDays} label="My bookings" to="/bookings" />
          <MenuLink icon={MessageSquare} label="Messages" to="/inquiries" count={messages} />
          <MenuLink icon={Bell} label="Notifications" to="/notifications" count={counters?.unread_notifications} />
          <MenuLink icon={Heart} label="Saved listings" to="/favorites" />
          <MenuLink icon={Gavel} label="Auctions" to="/auctions" />
        </MenuGroup>
        <MenuGroup title="Hosting">
          {isOwner() && <>
            <MenuLink icon={LayoutDashboard} label="Owner dashboard" to="/owner" />
            <MenuLink icon={Home} label="My properties" to="/owner/properties" />
          </>}
          {isHost() && <>
            <MenuLink icon={Hotel} label="My lodgings" to="/host/lodgings" />
            <MenuLink icon={ClipboardList} label="Guest reservations" to="/host/bookings" count={counters?.pending_reservations} />
            <MenuLink icon={Wallet} label="Payout details" to="/owner/payout-account" />
          </>}
          <MenuLink icon={ShieldCheck} label="My owner verification" to="/profile/verification" />
          <MenuLink icon={Users} label="Property-owning organizations" to="/organizations" />
          {!staff && !has('seller') && <MenuButton icon={Plus} label="List my own property" disabled={addRole.isPending} onClick={() => addRole.mutate('seller')} />}
          {!staff && !has('host') && <MenuButton icon={Plus} label="List my accommodation" disabled={addRole.isPending} onClick={() => addRole.mutate('host')} />}
          {!staff && !has('professional') && <MenuButton icon={Plus} label="Add professional service provider role" disabled={addRole.isPending} onClick={() => addRole.mutate('professional')} />}
        </MenuGroup>
        {policies && <MenuGroup title="Help and policies">
          <MenuLink icon={LifeBuoy} label="Help and support" href={policies.links.support} />
          <MenuLink icon={FileText} label="Terms of Service" href={policies.links.terms} />
          <MenuLink icon={FileText} label="Community Guidelines" href={policies.links.guidelines} />
          <MenuLink icon={FileText} label="Privacy Policy" href={policies.links.privacy} />
          <MenuLink icon={FileText} label="Refund Policy" href={policies.links.refunds} />
        </MenuGroup>}
        <MenuGroup title="Settings">
          <label className="menu-link"><Moon size={21} aria-hidden="true" /><span>Dark theme</span>
            <span className="switch"><input id="appearance-theme" type="checkbox" checked={theme === 'dark'} onChange={(event) => setTheme(event.target.checked ? 'dark' : 'light')} /><span className="slider" /></span></label>
          <MenuLink icon={Bell} label="Notification settings" to="/notifications/preferences" />
          <MenuLink icon={Ban} label="Blocked people" to="/profile/blocked" />
          <MenuButton icon={LogOut} label="Log out" onClick={() => void signOut()} />
          <Link id="delete-account" className="menu-link danger" to="/profile/delete"><Trash2 size={21} aria-hidden="true" /><span>Delete account</span></Link>
        </MenuGroup>
      </div>
    </div></div>
  );
}
