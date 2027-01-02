import { Compass } from 'lucide-react';
import { Link } from 'react-router-dom';
import { EmptyState } from '@/components/ui/States';

export default function NotFoundPage() {
  return (
    <div className="page-content"><div className="container narrow">
      <EmptyState icon={Compass} title="We could not find that page" text="It may have moved, or the address may be wrong."><Link className="btn btn-primary" to="/">Go to Home</Link></EmptyState>
    </div></div>
  );
}
