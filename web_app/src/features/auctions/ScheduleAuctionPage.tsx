import React from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useNavigate, useParams } from 'react-router-dom';
import toast from 'react-hot-toast';
import { auctionsApi } from '@/api/auctions';
import { propertiesApi } from '@/api/properties';
import PageHeader from '@/components/ui/PageHeader';
import { auctionRequest, scheduleProblem } from '@/lib/auctionSchedule';
import { extractApiError } from '@/lib/utils';

export default function ScheduleAuctionPage() {
  const { id = '' } = useParams();
  const navigate = useNavigate();
  const queryClient = useQueryClient();
  const { data: property } = useQuery({ queryKey: ['property', id], queryFn: () => propertiesApi.show(id) });
  const [form, setForm] = React.useState({ start: '', end: '', startingPrice: '', reservePrice: '' });
  const [problem, setProblem] = React.useState<string | null>(null);
  const field = (name: keyof typeof form) => ({
    value: form[name], onChange: (event: React.ChangeEvent<HTMLInputElement>) => { setForm({ ...form, [name]: event.target.value }); setProblem(null); },
  });
  const create = useMutation({
    mutationFn: auctionsApi.create,
    onSuccess: ({ data }) => {
      toast.success('Auction scheduled.');
      void queryClient.invalidateQueries({ queryKey: ['auctions'] });
      navigate(`/auctions/${data.public_id}`, { replace: true });
    },
    onError: (error) => setProblem(extractApiError(error)),
  });

  function submit(event: React.FormEvent) {
    event.preventDefault();
    const schedule = { ...form, start: new Date(form.start), end: new Date(form.end) };
    const found = scheduleProblem(schedule, new Date());
    setProblem(found);
    if (!found) create.mutate(auctionRequest(id, schedule));
  }

  return (
    <div className="page-content page-enter"><div className="container narrow">
      <PageHeader back="/owner/properties" title="Schedule auction" subtitle={property?.title} />
      <form className="card pad stack" onSubmit={submit}>
        <p className="muted">Schedule bidding for this property. It must be approved and available, and your owner verification must be current.</p>
        <div className="field-grid">
          <label className="form-label">Bidding starts<input type="datetime-local" className="form-control" required {...field('start')} /></label>
          <label className="form-label">Bidding closes<input type="datetime-local" className="form-control" required {...field('end')} /></label>
          <label className="form-label">Starting price{property?.currency && ` (${property.currency})`}<input inputMode="decimal" className="form-control" required {...field('startingPrice')} /></label>
          <label className="form-label">Reserve price (optional)<input inputMode="decimal" className="form-control" {...field('reservePrice')} /></label>
        </div>
        <p className="small muted">The reserve is the minimum acceptable amount. Kept private; must be at least the starting price.</p>
        {problem && <p role="alert" className="form-error">{problem}</p>}
        <button type="submit" className="btn btn-primary" disabled={create.isPending}>{create.isPending ? 'Scheduling…' : 'Schedule auction'}</button>
      </form>
    </div></div>
  );
}
