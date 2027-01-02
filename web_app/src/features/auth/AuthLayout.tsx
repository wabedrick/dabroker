import React from 'react';
import { Home } from 'lucide-react';

export default function AuthLayout({ title, text, children }: { title: string; text: string; children: React.ReactNode }) {
  return (
    <div className="auth-layout">
      <div className="auth-panel">
        <div className="auth-card page-enter">
          <img src="/icon.png" alt="" width={56} height={56} style={{ borderRadius: 16, marginBottom: 24 }} />
          {children}
        </div>
      </div>
      <aside className="auth-hero">
        <span className="auth-hero-icon"><Home size={30} aria-hidden="true" /></span>
        <h2>{title}</h2>
        <p>{text}</p>
      </aside>
    </div>
  );
}
