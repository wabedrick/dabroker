import { getInitials } from '@/lib/utils';

export default function Avatar({ name, src, size = 'md' }: { name?: string; src?: string | null; size?: 'sm' | 'md' | 'lg' | 'xl' }) {
  return (
    <span className={`avatar avatar-${size}`} aria-hidden="true">
      {src ? <img src={src} alt="" style={{ width: '100%', height: '100%', objectFit: 'cover', borderRadius: '50%' }} /> : getInitials(name)}
    </span>
  );
}
