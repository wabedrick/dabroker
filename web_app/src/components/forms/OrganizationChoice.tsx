import { useQuery } from '@tanstack/react-query';
import { organizationsApi } from '@/api/owner';
import { useAuthStore } from '@/store/authStore';

/** Lets people who may list for an organization choose who owns the new listing. */
export default function OrganizationChoice({ value, onChange }: { value: string; onChange: (id: string) => void }) {
  const name = useAuthStore((state) => state.user?.name);
  const { data = [] } = useQuery({ queryKey: ['organizations', 'choices'], queryFn: () => organizationsApi.list(1).then((page) => page.data.filter((item) => item.can_list)) });
  if (data.length === 0) return null;
  return (
    <label className="form-label">Owner of this listing
      <select className="form-control" value={value} onChange={(event) => onChange(event.target.value)}>
        <option value="">{name} (me)</option>
        {data.map((item) => <option key={item.id} value={item.id}>{item.legal_name}</option>)}
      </select>
    </label>
  );
}
