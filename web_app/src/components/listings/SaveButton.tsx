import React from 'react';
import { useQueryClient } from '@tanstack/react-query';
import { Heart } from 'lucide-react';
import toast from 'react-hot-toast';
import { lodgingsApi } from '@/api/lodgings';
import { propertiesApi } from '@/api/properties';
import { useRequireSignIn } from '@/lib/session';
import { extractApiError } from '@/lib/utils';

const apis = { property: propertiesApi, lodging: lodgingsApi };

/** Saves a property or a lodging for the signed-in person. */
export default function SaveButton({ kind, id, title, saved: initial = false, className = 'save-button' }: {
  kind: keyof typeof apis; id: string; title: string; saved?: boolean; className?: string;
}) {
  const queryClient = useQueryClient();
  const requireSignIn = useRequireSignIn();
  const [saved, setSaved] = React.useState(initial);
  const [busy, setBusy] = React.useState(false);
  React.useEffect(() => setSaved(initial), [initial, id]);

  async function toggle() {
    if (busy) return;
    const next = !saved;
    setBusy(true);
    setSaved(next);
    try {
      await (next ? apis[kind].addFavorite(id) : apis[kind].removeFavorite(id));
      void queryClient.invalidateQueries({ queryKey: ['favorites', kind] });
      void queryClient.invalidateQueries({ queryKey: [kind, id] });
      void queryClient.invalidateQueries({ queryKey: [kind === 'property' ? 'properties' : 'lodgings'], refetchType: 'none' });
    } catch (error) {
      setSaved(!next);
      toast.error(extractApiError(error));
    } finally {
      setBusy(false);
    }
  }

  return (
    <button type="button" className={`${className}${saved ? ' saved' : ''}`} aria-pressed={saved} title={saved ? 'Saved' : 'Save'}
      aria-label={`${saved ? 'Remove' : 'Save'} ${title}`} onClick={() => requireSignIn(() => void toggle())}>
      <Heart size={20} fill={saved ? 'currentColor' : 'none'} color={saved ? 'var(--color-danger)' : 'currentColor'} />
    </button>
  );
}
