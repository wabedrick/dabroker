import { NavLink } from 'react-router-dom';
import { Mail } from 'lucide-react';
import { useAuthStore } from '@/store/authStore';
import PolicyLinks, { usePolicies } from '@/components/safety/PolicyLinks';

export default function Footer() {
  const { data: policies } = usePolicies();
  const signedIn = useAuthStore((state) => state.user !== null);
  return (
    <footer className="footer-container">
      <div className="footer-top">
        <div className="footer-brand">
          <div className="footer-logo">
            Da<span>Broker</span>
          </div>
          <p className="footer-desc">
            Homes, land and places to stay, from the people who own them.
          </p>
        </div>

        <div className="footer-links">
          <h2 className="footer-title">Explore</h2>
          <NavLink to="/properties">Properties</NavLink>
          <NavLink to="/lodgings">Places to stay</NavLink>
          <NavLink to="/auctions">Auctions</NavLink>
          {!signedIn && <NavLink to="/auth/login">Sign in</NavLink>}
        </div>

        {policies && <div className="footer-links">
          <h2 className="footer-title">Policies</h2>
          <PolicyLinks />
            <a href={policies.links.refunds} target="_blank" rel="noopener noreferrer">Refund Policy</a>
            <a href={policies.links.delete_account} target="_blank" rel="noopener noreferrer">Delete your account</a>
            <a href={policies.links.support} target="_blank" rel="noopener noreferrer">Help and support</a>
        </div>}

        {policies?.support_email && <div className="footer-contact">
          <h2 className="footer-title">Contact</h2>
          <div className="contact-item">
            <Mail size={16} />
            <a href={`mailto:${policies.support_email}`} style={{ color: 'inherit' }}>{policies.support_email}</a>
          </div>
        </div>}
      </div>

      <div className="footer-bottom">
        <div className="footer-copyright">
          &copy; {new Date().getFullYear()} DaBroker. All rights reserved.
        </div>
      </div>

      <style>{`
        .footer-container {
          background-color: var(--color-surface);
          border-top: 1px solid var(--color-border);
          padding: 48px 0 20px;
          margin-top: clamp(72px, 8vw, 120px);
        }

        .footer-top {
          max-width: var(--content-max);
          margin: 0 auto;
          padding-inline: var(--gutter);
          display: grid;
          grid-template-columns: 2fr 1fr 1fr 1.5fr;
          gap: 40px;
          padding-bottom: 40px;
        }

        .footer-brand {
          display: flex;
          flex-direction: column;
          gap: 16px;
        }

        .footer-logo {
          font-family: var(--font-heading);
          font-size: 1.8rem;
          font-weight: 400;
          color: var(--color-text);
        }
        .footer-logo span {
          color: var(--color-primary);
        }

        .footer-desc {
          line-height: 1.6;
          color: var(--color-text-muted);
          max-width: 90%;
          font-size: 0.95rem;
        }

        .footer-links {
          display: flex;
          flex-direction: column;
          gap: 12px;
        }

        .footer-title {
          font-family: var(--font-heading);
          font-size: 1.1rem;
          font-weight: 400;
          color: var(--color-text);
          margin-bottom: 4px;
        }

        .footer-links a {
          color: var(--color-text-muted);
          text-decoration: none;
          font-size: 0.95rem;
          transition: color 0.2s, opacity 0.2s;
          width: fit-content;
        }

        .footer-links a:hover {
          opacity: 1;
          color: var(--color-primary);
        }

        .footer-contact {
          display: flex;
          flex-direction: column;
          gap: 16px;
        }

        .contact-item {
          display: flex;
          align-items: center;
          gap: 12px;
          color: var(--color-text-muted);
          font-size: 0.95rem;
        }

        .contact-item svg {
          color: var(--color-primary);
        }

        .footer-bottom {
          max-width: var(--content-max);
          margin: 0 auto;
          padding-inline: var(--gutter);
          display: flex;
          justify-content: space-between;
          align-items: center;
          padding-top: 24px;
          font-size: 0.85rem;
          color: var(--color-text-muted);
        }

        @media (max-width: 992px) {
          .footer-top {
            grid-template-columns: 1fr 1fr;
          }
          .footer-brand {
            grid-column: span 2;
          }
        }

        @media (max-width: 576px) {
          .footer-top {
            grid-template-columns: 1fr;
            gap: 32px;
          }
          .footer-brand {
            grid-column: span 1;
          }
          .footer-bottom {
            flex-direction: column;
            gap: 16px;
            text-align: center;
          }
        }
      `}</style>
    </footer>
  );
}
