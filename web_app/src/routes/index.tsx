import React from 'react';
import { createBrowserRouter, RouterProvider, Navigate, Outlet, ScrollRestoration, useLocation, useSearchParams } from 'react-router-dom';
import { useAuthStore } from '@/store/authStore';
import Navbar from '@/components/layout/Navbar';
import Footer from '@/components/layout/Footer';
import BottomNav from '@/components/layout/BottomNav';
import PolicyAgreement from '@/components/safety/PolicyAgreement';
import { Toaster } from 'react-hot-toast';
import ErrorPage from '@/features/ErrorPage';
import { returnPath, signInPath } from '@/lib/returnPath';

// Lazy-loaded pages
const HomePage            = React.lazy(() => import('@/features/home/HomePage'));
const PropertyListPage    = React.lazy(() => import('@/features/properties/PropertyListPage'));
const PropertyDetailPage  = React.lazy(() => import('@/features/properties/PropertyDetailPage'));
const AddPropertyPage     = React.lazy(() => import('@/features/properties/AddPropertyPage'));
const OwnerPropertyPage   = React.lazy(() => import('@/features/properties/OwnerPropertyPage'));
const ScheduleAuctionPage = React.lazy(() => import('@/features/auctions/ScheduleAuctionPage'));
const RoomsPage           = React.lazy(() => import('@/features/rooms/RoomsPage'));
const OwnerDashboardPage  = React.lazy(() => import('@/features/owner/OwnerDashboardPage'));
const PayoutAccountPage   = React.lazy(() => import('@/features/owner/PayoutAccountPage'));
const OrganizationsPage   = React.lazy(() => import('@/features/owner/OrganizationsPage'));
const OrganizationPage    = React.lazy(() => import('@/features/owner/OrganizationPage'));
const PropertyPromotionPage = React.lazy(() => import('@/features/properties/PropertyPromotionPage'));
const ComparePropertiesPage = React.lazy(() => import('@/features/properties/ComparePropertiesPage'));

const LodgingListPage     = React.lazy(() => import('@/features/lodgings/LodgingListPage'));
const LodgingDetailPage   = React.lazy(() => import('@/features/lodgings/LodgingDetailPage'));
const HostLodgingPage     = React.lazy(() => import('@/features/lodgings/HostLodgingPage'));
const AddLodgingPage      = React.lazy(() => import('@/features/lodgings/AddLodgingPage'));

const BookingListPage     = React.lazy(() => import('@/features/bookings/BookingListPage'));
const BookingDetailPage   = React.lazy(() => import('@/features/bookings/BookingDetailPage'));
const HostBookingPage     = React.lazy(() => import('@/features/bookings/HostBookingPage'));

const InquiryListPage     = React.lazy(() => import('@/features/inquiries/InquiryListPage'));
const ChatPage            = React.lazy(() => import('@/features/inquiries/ChatPage'));

const ProfilePage         = React.lazy(() => import('@/features/profile/ProfilePage'));
const EditProfilePage     = React.lazy(() => import('@/features/profile/EditProfilePage'));

const DeleteAccountPage   = React.lazy(() => import('@/features/profile/DeleteAccountPage'));
const BlockedPeoplePage   = React.lazy(() => import('@/features/profile/BlockedPeoplePage'));

const FavoritesPage       = React.lazy(() => import('@/features/favorites/FavoritesPage'));
const NotificationListPage  = React.lazy(() => import('@/features/notifications/NotificationListPage'));
const NotifPrefsPage      = React.lazy(() => import('@/features/notifications/NotifPrefsPage'));

const AuctionListPage     = React.lazy(() => import('@/features/auctions/AuctionListPage'));
const AuctionDetailPage   = React.lazy(() => import('@/features/auctions/AuctionDetailPage'));

const AdminNav            = React.lazy(() => import('@/features/admin/AdminNav'));
const AdminDashboard      = React.lazy(() => import('@/features/admin/AdminDashboard'));
const AdminDeletionRequests = React.lazy(() => import('@/features/admin/AdminDeletionRequests'));
const AdminUsers          = React.lazy(() => import('@/features/admin/AdminUsers'));
const AdminProperties     = React.lazy(() => import('@/features/admin/AdminProperties'));
const AdminLodgings       = React.lazy(() => import('@/features/admin/AdminLodgings'));
const AdminMarketplaceRollout = React.lazy(() => import('@/features/admin/AdminMarketplaceRollout'));
const AdminMarketplaceCatalog = React.lazy(() => import('@/features/admin/AdminMarketplaceCatalog'));
const AdminBilling = React.lazy(() => import('@/features/admin/AdminBilling'));
const AdminSettlements = React.lazy(() => import('@/features/admin/AdminSettlements'));
const OwnerVerificationPage = React.lazy(() => import('@/features/profile/OwnerVerificationPage'));
const AdminVerifications = React.lazy(() => import('@/features/admin/AdminVerifications'));
const AdminReports = React.lazy(() => import('@/features/admin/AdminReports'));
const AdminLogs           = React.lazy(() => import('@/features/admin/AdminLogs'));

const LoginPage           = React.lazy(() => import('@/features/auth/LoginPage'));
const RegisterPage        = React.lazy(() => import('@/features/auth/RegisterPage'));
const OtpPage             = React.lazy(() => import('@/features/auth/OtpPage'));
const ForgotPasswordPage  = React.lazy(() => import('@/features/auth/ForgotPasswordPage'));
const ResetPasswordPage   = React.lazy(() => import('@/features/auth/ResetPasswordPage'));

const NotFoundPage        = React.lazy(() => import('@/features/NotFoundPage'));

// ─── Guards ────────────────────────────────────────────────────────
function RequireAuth() {
  const isAuthenticated = useAuthStore((s) => s.isAuthenticated)();
  const { pathname, search } = useLocation();
  if (!isAuthenticated) return <Navigate to={signInPath(pathname + search)} replace />;
  return <Outlet />;
}

function RequireAdmin() {
  const isAdmin = useAuthStore((s) => s.isAdmin)();
  if (!isAdmin) return <Navigate to="/" replace />;
  return <Outlet />;
}

function RequireGuest() {
  const isAuthenticated = useAuthStore((s) => s.isAuthenticated)();
  const [search] = useSearchParams();
  if (isAuthenticated) return <Navigate to={returnPath(search.get('from'))} replace />;
  return <Outlet />;
}

// ─── Root layout ───────────────────────────────────────────────────
/** Pages with their own way out and their own controls at the bottom of the screen. */
const focusedPages = /^\/(auth\/|inquiries\/[^/]+|host\/lodgings\/(new|[^/]+\/edit)$)/;

function RootLayout() {
  const { pathname } = useLocation();
  const focused = focusedPages.test(pathname);
  return (
    <div className={`app-shell${focused ? ' no-tabs' : ''}`}>
      <a className="skip-link" href="#content">Skip to content</a>
      <Navbar />
      <main id="content" tabIndex={-1}>
        <React.Suspense fallback={<PageLoader />}>
          <Outlet />
        </React.Suspense>
      </main>
      <Toaster
        position="top-center"
        toastOptions={{
          style: {
            background: 'var(--color-surface)',
            color: 'var(--color-text)',
            border: '1px solid var(--color-border)',
            borderRadius: '14px',
          },
        }}
      />
      <PolicyAgreement />
      {!focused && <><Footer /><BottomNav /></>}
      <ScrollRestoration />
    </div>
  );
}

function AuthLayout({ children }: { children?: React.ReactNode }) {
  return (
    <React.Suspense fallback={<PageLoader />}>
      {children || <Outlet />}
    </React.Suspense>
  );
}

function PageLoader() {
  return (
    <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', minHeight: '60vh' }}>
      <div className="spinner spinner-lg" />
    </div>
  );
}

// ─── Router ────────────────────────────────────────────────────────
const router = createBrowserRouter([
  {
    element: <RootLayout />,
    errorElement: <ErrorPage />,
    children: [
      // Public routes
      { index: true,                          element: <HomePage /> },
      { path: 'properties',                   element: <PropertyListPage /> },
      { path: 'properties/compare',           element: <ComparePropertiesPage /> },
      { path: 'properties/:id',               element: <PropertyDetailPage /> },
      { path: 'lodgings',                     element: <LodgingListPage /> },
      { path: 'lodgings/:id',                 element: <LodgingDetailPage /> },
      { path: 'auctions',                     element: <AuctionListPage /> },
      { path: 'auctions/:id',                 element: <AuctionDetailPage /> },
      { path: 'auth/forgot-password',         element: <AuthLayout><ForgotPasswordPage /></AuthLayout> },
      { path: 'auth/reset-password',          element: <AuthLayout><ResetPasswordPage /></AuthLayout> },

      // Auth routes (guest only)
      {
        element: <RequireGuest />,
        children: [
          { path: 'auth/login',               element: <AuthLayout><LoginPage /></AuthLayout> },
          { path: 'auth/register',            element: <AuthLayout><RegisterPage /></AuthLayout> },
          { path: 'auth/otp',                 element: <AuthLayout><OtpPage /></AuthLayout> },
        ],
      },

      // Protected routes
      {
        element: <RequireAuth />,
        children: [
          { path: 'profile',                  element: <ProfilePage /> },
          { path: 'profile/verification', element: <OwnerVerificationPage /> },
          { path: 'profile/edit',             element: <EditProfilePage /> },
          { path: 'profile/delete',           element: <DeleteAccountPage /> },
          { path: 'profile/blocked',          element: <BlockedPeoplePage /> },
          { path: 'favorites',               element: <FavoritesPage /> },
          { path: 'notifications',           element: <NotificationListPage /> },
          { path: 'notifications/preferences', element: <NotifPrefsPage /> },

          { path: 'bookings',                element: <BookingListPage /> },
          { path: 'bookings/:id',            element: <BookingDetailPage /> },
          { path: 'bookings/host',           element: <Navigate to="/host/bookings" replace /> },

          { path: 'inquiries',               element: <InquiryListPage /> },
          { path: 'inquiries/:id',           element: <ChatPage /> },

          { path: 'properties/new',          element: <AddPropertyPage /> },
          { path: 'properties/:id/edit',     element: <AddPropertyPage /> },
          { path: 'owner',                   element: <OwnerDashboardPage /> },
          { path: 'owner/payout-account',    element: <PayoutAccountPage /> },
          { path: 'owner/properties',        element: <OwnerPropertyPage /> },
          { path: 'owner/properties/:id/rooms', element: <RoomsPage kind="property" /> },
          { path: 'owner/properties/:id/auction', element: <ScheduleAuctionPage /> },
          { path: 'organizations',           element: <OrganizationsPage /> },
          { path: 'organizations/:id',       element: <OrganizationPage /> },
          { path: 'owner/properties/:id/promote', element: <PropertyPromotionPage /> },

          { path: 'host/lodgings',           element: <HostLodgingPage /> },
          { path: 'host/lodgings/new',       element: <AddLodgingPage /> },
          { path: 'host/lodgings/:id/edit',  element: <AddLodgingPage /> },
          { path: 'host/lodgings/:id/rooms', element: <RoomsPage kind="lodging" /> },
          { path: 'host/bookings',           element: <HostBookingPage /> },
        ],
      },

      // Admin routes
      {
        path: 'admin',
        element: <RequireAdmin />,
        children: [{ element: <AdminNav />, children: [
          { index: true,                     element: <AdminDashboard /> },
          { path: 'users',                   element: <AdminUsers /> },
          { path: 'properties',              element: <AdminProperties /> },
          { path: 'lodgings',               element: <AdminLodgings /> },
          { path: 'marketplace-rollout', element: <AdminMarketplaceRollout /> },
          { path: 'marketplace-catalog', element: <AdminMarketplaceCatalog /> },
          { path: 'billing', element: <AdminBilling /> },
          { path: 'settlements', element: <AdminSettlements /> },
          { path: 'verifications', element: <AdminVerifications /> },
          { path: 'deletion-requests', element: <AdminDeletionRequests /> },
          { path: 'reports', element: <AdminReports /> },
          { path: 'property-reports', element: <Navigate to="/admin/reports" replace /> },
          { path: 'logs',                    element: <AdminLogs /> },
        ] }],
      },

      // 404
      { path: '*', element: <NotFoundPage /> },
    ],
  },
]);

export default function AppRouter() {
  return <RouterProvider router={router} />;
}
