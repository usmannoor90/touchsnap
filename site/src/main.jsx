import { hydrateRoot, createRoot } from 'react-dom/client';
import App from './App.jsx';
import './style.css';

const root = document.getElementById('root');
root.firstElementChild ? hydrateRoot(root, <App />) : createRoot(root).render(<App />);
