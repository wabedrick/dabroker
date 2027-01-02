// All shared TypeScript types/interfaces for the DaBroker app

// ─── Auth & Users ────────────────────────────────────────────────
export interface User {
  id: number;
  public_id?: string;
  name: string;
  email?: string;
  phone?: string;
  avatar?: string;
  roles: string[];
  permissions: string[];
  preferred_role?: string;
  email_verified_at?: string;
  phone_verified_at?: string;
  is_banned?: boolean;
  status?: string;
  created_at?: string;
}

export interface AuthState {
  user: User | null;
  token: string | null;
}

export type ProfileUpdate = Partial<Pick<User, 'name' | 'email' | 'phone'>>;

export interface LoginRequest {
  identifier: string;
  password: string;
  /** The emailed code administrators enter as their second step. */
  otp?: string;
  /** Skip the code on this browser for the next 7 days. */
  trust_device?: boolean;
}

export interface RegisterRequest {
  name: string;
  email: string;
  phone?: string;
  country_code?: string;
  password: string;
  password_confirmation: string;
  preferred_role: 'buyer' | 'seller' | 'host' | 'professional';
  accepted_policy_version?: string;
}

export interface OtpVerifyRequest {
  identifier: string;
  otp: string;
  purpose: 'registration' | 'login';
}

// ─── Properties ──────────────────────────────────────────────────
export interface PropertyMedia {
  id: number | string;
  uuid?: string;
  url?: string;
  thumb_url?: string;       // legacy alias (not sent by API)
  thumbnail_url?: string;   // sent by API
  preview_url?: string;     // sent by API
  name?: string;
  caption?: string;
  type?: string;
}

export interface PropertyOwner {
  id: number;
  name: string;
  avatar?: string;
  email?: string;
  phone?: string;
  preferred_role?: string;
}

/** A room as the server sends it, for lodgings and for properties alike. */
export interface Room {
  /** Public id. */
  id: string;
  name: string;
  price?: number | string;
  currency?: string;
  room_type?: string | null;
  bed_type?: string | null;
  capacity?: number | null;
  quantity?: number | null;
  description?: string | null;
  features?: string[] | null;
  is_available?: boolean;
  /** Lodging rooms send `media`, property rooms send `gallery`. */
  media?: PropertyMedia[];
  gallery?: PropertyMedia[];
}

export interface PriceHistoryEntry {
  price: number;
  currency: string;
  recorded_at: string;
}

export interface Property {
  identity_checks?: { identity_verified: boolean; organization_verified: boolean; physically_inspected?: boolean };
  id: string;
  slug: string;
  title: string;
  description?: string;
  price?: number;
  currency?: string;
  type?: string;
  category?: 'rent' | 'sale';
  status?: string;
  address?: string;
  city?: string;
  state?: string;
  country?: string;
  latitude?: number;
  longitude?: number;
  size?: number;
  size_unit?: string;
  house_age?: number;
  is_available?: boolean;
  verified_at?: string;
  created_at?: string;
  updated_at?: string;
  available_from?: string;
  gallery?: PropertyMedia[];
  rooms?: Room[];
  owner?: PropertyOwner;
  amenities?: string[];
  metadata?: Record<string, unknown>;
  is_favorited?: boolean;
  price_history?: PriceHistoryEntry[];
  similar_properties?: Property[];
  video_url?: string;
  virtual_tour_url?: string;
  nearby_places?: { name: string; type: string; distance: string }[];
  distance_km?: number;
  approval_status?: string;
}

export interface PropertyQueryParams {
  search?: string;
  category?: string;
  type?: string;
  min_price?: number;
  max_price?: number;
  currency?: string;
  amenities?: string[];
  city?: string;
  latitude?: number;
  longitude?: number;
  radius_km?: number;
  sort?: string;
  page?: number;
  per_page?: number;
}

// ─── Lodgings ─────────────────────────────────────────────────────
export type LodgingRoom = Room;

export interface Lodging {
  status?: string;
  identity_checks?: Property['identity_checks'];
  ownership_evidence_reviewed?: boolean;
  /** Public id. */
  id: string;
  slug: string;
  title: string;
  description?: string;
  type?: string;
  city?: string;
  state?: string;
  country?: string;
  address?: string;
  latitude?: number;
  longitude?: number;
  price_per_night?: number;
  currency?: string;
  star_rating?: number;
  /** Local time as "HH:MM". */
  check_in_time?: string;
  amenities?: string[];
  media?: PropertyMedia[];
  rooms?: LodgingRoom[];
  host?: PropertyOwner & { is_superhost?: boolean };
  max_guests?: number;
  total_rooms?: number;
  rules?: string[] | null;
  is_favorited?: boolean;
  distance?: number;
  /** The price of the whole stay, sent when dates were searched. */
  stay_quote?: { total: number | string; currency: string; nights: number } | null;
  is_available?: boolean;
  verified_at?: string;
  created_at?: string;
  updated_at?: string;
  approval_status?: string;
  average_rating?: number;
  ratings_count?: number;
}

export interface LodgingQueryParams {
  search?: string;
  type?: string;
  city?: string;
  min_price?: number;
  max_price?: number;
  currency?: string;
  latitude?: number;
  longitude?: number;
  radius_km?: number;
  check_in?: string;
  check_out?: string;
  guests?: number;
  rooms_count?: number;
  amenities?: string[];
  sort_by?: string;
  page?: number;
}

// ─── Bookings ─────────────────────────────────────────────────────
export type BookingStatus = 'confirmed' | 'pending' | 'rejected' | 'cancelled' | 'completed';

export interface BookingPayment {
  status: string;
  can_pay?: boolean;
  /** A practice payment: no money moves. */
  test?: boolean;
  paid_at?: string | null;
  due_at?: string | null;
  rules?: string[];
  cancel_note?: string | null;
  message?: string | null;
  can_confirm_arrival?: boolean;
  can_report_problem?: boolean;
  needs_payout_details?: boolean;
}

export interface Booking {
  id: number;
  public_id: string;
  lodging?: Lodging;
  lodging_room?: LodgingRoom | null;
  user?: User;
  check_in: string;
  /** Local time as "HH:MM". */
  check_in_time?: string;
  check_out: string;
  guests_count?: number;
  rooms_count?: number;
  total_price?: number | string;
  price_currency?: string;
  status: BookingStatus;
  cancellation_reason?: string | null;
  /** Present on a single booking. The sentences come from the server. */
  payment?: BookingPayment;
  notes?: string | null;
  created_at?: string;
}

// ─── Inquiries ────────────────────────────────────────────────────
export interface InquiryMessage {
  id: string;
  sender_id: number;
  sender?: User;
  message: string;
  created_at: string;
  read_at?: string;
}

export interface Inquiry {
  conversation_title?: string;
  id: number;
  public_id: string;
  property?: Property;
  sender?: Pick<User, 'id' | 'name'>;
  owner?: Pick<User, 'id' | 'name'>;
  message?: string;
  status?: string;
  /** When the owner, and the person who wrote, last opened the conversation. */
  read_at?: string | null;
  buyer_read_at?: string | null;
  messages?: InquiryMessage[];
  created_at?: string;
}

// ─── Notifications ────────────────────────────────────────────────
export interface NotificationCounters {
  unread_inquiries: number;
  buyer_unread_inquiries: number;
  unread_favorites: number;
  saved_favorites: number;
  pending_reservations: number;
  confirmed_bookings: number;
  unread_notifications: number;
}

export interface AppNotification {
  id: string;
  type: string;
  title: string;
  body: string;
  target?: { kind: string; id: string } | null;
  read_at?: string | null;
  created_at: string;
}

export interface NotificationPreferences {
  inquiries: { push: boolean; email: boolean };
  favorites: { push: boolean; email: boolean };
}

/** Somebody who saved one of the owner's properties. */
export interface InterestedBuyer {
  id: number | string;
  favorited_at?: string;
  owner_read_at?: string | null;
  property?: { id: string; title: string; status?: string };
  buyer?: { id: number; name: string };
}

export interface OwnerDashboard {
  counts: { total: number; pending: number; approved: number; rejected: number };
  notifications?: Partial<NotificationCounters>;
  recent_interested_buyers?: InterestedBuyer[];
}

export interface PayoutAccount {
  method: 'mobile_money' | 'bank';
  provider: string;
  account_name: string;
  /** Hidden except for the last digits when read back. */
  account_number: string;
}

export interface Organization {
  id: string;
  legal_name: string;
  is_representative?: boolean;
  can_list?: boolean;
}

// ─── Ratings ──────────────────────────────────────────────────────
export interface Rating {
  id: number;
  user?: User;
  lodging_id?: number;
  rating: number;
  review?: string;
  created_at?: string;
}

// ─── Admin ────────────────────────────────────────────────────────
export interface AdminStats {
  users: { total: number; new_today: number; brokers: number };
  properties: { total: number; pending: number; approved: number };
  lodgings: { total: number; pending: number; approved: number };
  bookings: { total: number; today: number };
}

export interface AdminAnalyticsPoint {
  date: string;
  properties: number;
  bookings: number;
  users: number;
}

export interface ModerationLog {
  id: number;
  action: string;
  target_type: string;
  target_id: number;
  moderator?: User;
  notes?: string;
  created_at?: string;
}

// ─── Auctions ─────────────────────────────────────────────────────
export interface AuctionBid {
  id: number;
  public_id: string;
  amount: number | string;
  currency?: string;
  created_at?: string;
}

export interface Auction {
  id: number;
  public_id: string;
  property?: Property;
  title?: string;
  description?: string;
  starting_price: number | string;
  current_price?: number | string | null;
  currency?: string;
  end_time?: string;
  start_time?: string;
  seller_id?: number;
  server_time?: string;
  minimum_next_bid?: number | string;
  /** Sent when signed in. Only identity-verified people may bid. */
  viewer_identity_verified?: boolean;
  bid_increment?: number | string;
  status?: string;
  /** Where the signed-in person stands in this auction. */
  viewer_bid_status?: string;
  bids?: AuctionBid[];
  bid_count?: number;
  created_at?: string;
}

// ─── API helpers ──────────────────────────────────────────────────
export interface PaginatedResponse<T> {
  data: T[];
  meta: {
    current_page: number;
    last_page: number;
    per_page: number;
    total: number;
  };
  links?: { next?: string; prev?: string };
}

export interface ApiError {
  message: string;
  errors?: Record<string, string[]>;
}
