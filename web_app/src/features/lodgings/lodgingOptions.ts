import {
  AirVent, BedDouble, Bus, Car, ChefHat, Check, Coffee, ConciergeBell, Dumbbell, Flame, Home, Hotel, House, Martini, PawPrint,
  Palmtree, ShieldCheck, Tent, TreePine, Tv, Utensils, WashingMachine, Waves, Wifi, Zap, type LucideIcon,
} from 'lucide-react';

export const lodgingTypes: { value: string; label: string; icon: LucideIcon; text: string }[] = [
  { value: 'hotel', label: 'Hotel', icon: Hotel, text: 'Full service hotel' },
  { value: 'resort', label: 'Resort', icon: Palmtree, text: 'Beach or mountain resort' },
  { value: 'lodge', label: 'Lodge', icon: TreePine, text: 'Nature or game lodge' },
  { value: 'cabin', label: 'Cabin', icon: House, text: 'Private cabin' },
  { value: 'campsite', label: 'Camping', icon: Tent, text: 'Tent or cabin camping' },
  { value: 'bnb', label: 'B&B', icon: Coffee, text: 'Bed and breakfast' },
  { value: 'villa', label: 'Villa', icon: Home, text: 'Private villa or house' },
  { value: 'guest_house', label: 'Guesthouse', icon: BedDouble, text: 'Small guesthouse' },
];

const amenityIcons: Record<string, LucideIcon> = {
  WiFi: Wifi, Pool: Waves, Spa: Flame, Restaurant: Utensils, Gym: Dumbbell, Parking: Car, 'Room Service': ConciergeBell,
  Bar: Martini, 'Air Conditioning': AirVent, Kitchen: ChefHat, TV: Tv, Laundry: WashingMachine, 'Pet Friendly': PawPrint,
  'Airport Shuttle': Bus, '24h Security': ShieldCheck, Generator: Zap,
};
export const lodgingAmenities = Object.keys(amenityIcons);

const byName = new Map(Object.entries(amenityIcons).map(([name, icon]) => [name.toLowerCase(), icon]));
const otherNames: Record<string, string> = { 'wi-fi': 'wifi', 'swimming pool': 'pool', ac: 'air conditioning', 'air-conditioning': 'air conditioning' };

export const amenityIcon = (name: string): LucideIcon => {
  const key = name.trim().toLowerCase();
  return byName.get(otherNames[key] ?? key) ?? Check;
};
