import { createRoot } from 'react-dom/client';
import { App } from './App';
import { askHelper } from './platform.web';
askHelper().then(() => createRoot(document.getElementById('root')!).render(<App />));
