import React from 'react';
import { NavLink } from 'react-router-dom';
import { Mail, MapPin, Phone } from 'lucide-react';

const FacebookIcon = ({ size = 18 }) => (
  <svg xmlns="http://www.w3.org/2000/svg" width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M18 2h-3a5 5 0 0 0-5 5v3H7v4h3v8h4v-8h3l1-4h-4V7a1 1 0 0 1 1-1h3z"/></svg>
);
const TwitterIcon = ({ size = 18 }) => (
  <svg xmlns="http://www.w3.org/2000/svg" width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M22 4s-.7 2.1-2 3.4c1.6 10-9.4 17.3-18 11.6 2.2.1 4.4-.6 6-2C3 15.5.5 9.6 3 5c2.2 2.6 5.6 4.1 9 4-.9-4.2 4-6.6 7-3.8 1.1 0 3-1.2 3-1.2z"/></svg>
);
const InstagramIcon = ({ size = 18 }) => (
  <svg xmlns="http://www.w3.org/2000/svg" width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><rect x="2" y="2" width="20" height="20" rx="5" ry="5"/><path d="M16 11.37A4 4 0 1 1 12.63 8 4 4 0 0 1 16 11.37z"/><line x1="17.5" y1="6.5" x2="17.51" y2="6.5"/></svg>
);
const LinkedinIcon = ({ size = 18 }) => (
  <svg xmlns="http://www.w3.org/2000/svg" width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M16 8a6 6 0 0 1 6 6v7h-4v-7a2 2 0 0 0-2-2 2 2 0 0 0-2 2v7h-4v-7a6 6 0 0 1 6-6z"/><rect x="2" y="9" width="4" height="12"/><circle cx="4" cy="4" r="2"/></svg>
);

export default function Footer() {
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
          <div className="footer-socials">
            <a href="#" aria-label="Facebook"><FacebookIcon size={18} /></a>
            <a href="#" aria-label="Twitter"><TwitterIcon size={18} /></a>
            <a href="#" aria-label="Instagram"><InstagramIcon size={18} /></a>
            <a href="#" aria-label="LinkedIn"><LinkedinIcon size={18} /></a>
          </div>
        </div>

        <div className="footer-links">
          <h4 className="footer-title">Explore</h4>
          <NavLink to="/">Properties</NavLink>
          <NavLink to="/lodgings">Lodgings</NavLink>
          <NavLink to="/auctions">Auctions</NavLink>
          <NavLink to="/auth/login">Sign In</NavLink>
        </div>

        <div className="footer-links">
          <h4 className="footer-title">Company</h4>
          <a href="#">About Us</a>
          <a href="#">Careers</a>
          <a href="#">Privacy Policy</a>
          <a href="#">Terms of Service</a>
        </div>

        <div className="footer-contact">
          <h4 className="footer-title">Contact</h4>
          <div className="contact-item">
            <MapPin size={16} />
            <span>123 Broker Ave, City Center, RW</span>
          </div>
          <div className="contact-item">
            <Phone size={16} />
            <span>+250 (0) 788 123 456</span>
          </div>
          <div className="contact-item">
            <Mail size={16} />
            <span>hello@dabroker.com</span>
          </div>
        </div>
      </div>

      <div className="footer-bottom">
        <div className="footer-copyright">
          &copy; {new Date().getFullYear()} DaBroker. All rights reserved.
        </div>
        <div className="footer-bottom-links">
          <a href="#">Security</a>
          <a href="#">Cookies</a>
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

        .footer-socials {
          display: flex;
          gap: 12px;
          margin-top: 8px;
        }

        .footer-socials a {
          display: flex;
          align-items: center;
          justify-content: center;
          width: 36px;
          height: 36px;
          border-radius: 50%;
          background: var(--color-background);
          color: var(--color-text);
          border: 1px solid var(--color-border);
          transition: all 0.2s ease;
        }

        .footer-socials a:hover {
          background: var(--color-primary);
          color: white;
          border-color: var(--color-primary);
          transform: translateY(-2px);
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

        .footer-bottom-links {
          display: flex;
          gap: 16px;
        }

        .footer-bottom-links a {
          color: inherit;
          text-decoration: none;
        }
        .footer-bottom-links a:hover {
          color: var(--color-primary);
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
