import { TriangleAlert } from 'lucide-react';

/** Shown when a page breaks, or cannot load because the site was updated while it was open. */
export default function ErrorPage() {
  return (
    <main className="page-content"><div className="container narrow">
      <div className="empty-state" role="alert">
        <span className="empty-state-icon"><TriangleAlert size={30} /></span>
        <h1 style={{ fontSize: '1.8rem' }}>Something went wrong</h1>
        <p>Load the page again. If it keeps happening, go back to Home.</p>
        <div className="row"><button type="button" className="btn btn-primary" onClick={() => window.location.reload()}>Load again</button><a className="btn btn-secondary" href="/">Go to Home</a></div>
      </div>
    </div></main>
  );
}
