import { NavLink } from 'react-router-dom';

/** Moves between the three things people can look for. */
export default function ExploreSwitch() {
  return (
    <nav className="explore-switch" aria-label="What to explore">
      <NavLink to="/properties">Properties</NavLink>
      <NavLink to="/lodgings">Stays</NavLink>
      <NavLink to="/auctions">Auctions</NavLink>
    </nav>
  );
}
