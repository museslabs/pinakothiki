// Set by the inline <head> script in layouts/Base.astro, and called by ThemeToggle.astro.
interface Window {
  __setTheme: (choice: 'light' | 'dark' | null) => void;
}
