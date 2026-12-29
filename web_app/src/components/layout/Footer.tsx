import { NavLink } from 'react-router-dom';
import { Mail } from 'lucide-react';
import PolicyLinks, { usePolicies } from '@/components/safety/PolicyLinks';

export default function Footer() {
  const { data: policies } = usePolicies();
  return (
    <footer className="footer-container">
      <div className="footer-top">
        <div className="footer-brand">
          <div className="footer-logo">
            Da<span>Broker</span>
          </div>
          <p className="footer-desc">
            Your premium gateway to exceptional properties and seamless lodgings.
            Experience real estate and hospitality at its finest with our
            innovative platform.
          </p>
        </div>

        <div className="footer-links">
          <h4 className="footer-title">Explore</h4>
          <NavLink to="/">Properties</NavLink>
          <NavLink to="/lodgings">Lodgings</NavLink>
          <NavLink to="/auctions">Auctions</NavLink>
          <NavLink to="/auth/login">Sign In</NavLink>
        </div>

        <div className="footer-links">
          <h4 className="footer-title">Policies</h4>
          <PolicyLinks />
          {policies && <>
            <a href={policies.links.refunds} target="_blank" rel="noopener noreferrer">Refund Policy</a>
            <a href={policies.links.delete_account} target="_blank" rel="noopener noreferrer">Delete your account</a>
            <a href={policies.links.support} target="_blank" rel="noopener noreferrer">Help and support</a>
          </>}
        </div>

        {policies?.support_email && <div className="footer-contact">
          <h4 className="footer-title">Contact</h4>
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
          padding: 60px 20px 20px;
          margin-top: 60px;
          color: var(--color-text);
        }

        .footer-top {
          max-width: 1200px;
          margin: 0 auto;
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
          font-weight: 700;
          color: var(--color-text);
          letter-spacing: -0.03em;
        }
        .footer-logo span {
          color: var(--color-primary);
        }

        .footer-desc {
          line-height: 1.6;
          opacity: 0.8;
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
          font-weight: 600;
          color: var(--color-text);
          margin-bottom: 8px;
        }

        .footer-links a {
          color: var(--color-text);
          opacity: 0.8;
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
          opacity: 0.8;
          font-size: 0.95rem;
        }

        .contact-item svg {
          color: var(--color-primary);
        }

        .footer-bottom {
          max-width: 1200px;
          margin: 0 auto;
          display: flex;
          justify-content: space-between;
          align-items: center;
          padding-top: 24px;
          border-top: 1px solid var(--color-border);
          font-size: 0.85rem;
          opacity: 0.7;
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
