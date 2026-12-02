import React from 'react';
import { useNavigate } from 'react-router-dom';

export default function NotFoundPage() {
  const navigate = useNavigate();
  return (
    <div className="page-content" style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', minHeight: '60vh' }}>
      <div className="empty-state">
        <div style={{ fontSize: '4rem', fontWeight: 800, color: 'var(--color-primary-muted)', marginBottom: 16 }}>404</div>
        <h2 style={{ marginBottom: 12 }}>Page Not Found</h2>
        <p style={{ color: 'var(--color-text-muted)', marginBottom: 24 }}>The page you are looking for doesn't exist or has been moved.</p>
        <button className="btn btn-primary" onClick={() => navigate('/')}>Return to Home</button>
      </div>
    </div>
  );
}
