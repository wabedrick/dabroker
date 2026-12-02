import { NavLink, useNavigate } from 'react-router-dom';
import { Home, Hotel, Heart, CalendarDays, User } from 'lucide-react';
import { useAuthStore } from '@/store/authStore';

export default function BottomNav() {
  const { isAuthenticated } = useAuthStore();
  const navigate = useNavigate();

  return (
    <nav className="bottom-nav" aria-label="Mobile navigation">
      <div className="bottom-nav-inner">
        <NavLink to="/" end className={({ isActive }) => `bottom-nav-item${isActive ? ' active' : ''}`}>
          <span className="bottom-nav-item-icon"><Home size={22} /></span>
          Explore
        </NavLink>

        <NavLink to="/lodgings" className={({ isActive }) => `bottom-nav-item${isActive ? ' active' : ''}`}>
          <span className="bottom-nav-item-icon"><Hotel size={22} /></span>
          Lodgings
        </NavLink>

        {isAuthenticated() ? (
          <>
            <NavLink to="/favorites" className={({ isActive }) => `bottom-nav-item${isActive ? ' active' : ''}`}>
              <span className="bottom-nav-item-icon"><Heart size={22} /></span>
              Wishlists
            </NavLink>

            <NavLink to="/bookings" className={({ isActive }) => `bottom-nav-item${isActive ? ' active' : ''}`}>
              <span className="bottom-nav-item-icon"><CalendarDays size={22} /></span>
              Trips
            </NavLink>

            <NavLink to="/profile" className={({ isActive }) => `bottom-nav-item${isActive ? ' active' : ''}`}>
              <span className="bottom-nav-item-icon"><User size={22} /></span>
              Profile
            </NavLink>
          </>
        ) : (
          <>
            <NavLink to="/favorites" className={({ isActive }) => `bottom-nav-item${isActive ? ' active' : ''}`}>
              <span className="bottom-nav-item-icon"><Heart size={22} /></span>
              Wishlists
            </NavLink>

            <button className="bottom-nav-item" onClick={() => navigate('/auth/login')}>
              <span className="bottom-nav-item-icon"><User size={22} /></span>
              Sign in
            </button>
          </>
        )}
      </div>
    </nav>
  );
}
