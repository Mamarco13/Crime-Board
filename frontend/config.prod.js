// Configuración de producción: mismo origen servido por Nginx.
(() => {
  const origin = window.location.origin;
  window.OPENCRIME_API = {
    level: `${origin}/svc/level`,
    engine: `${origin}/svc/engine`,
    user: `${origin}/svc/user`,
    rating: `${origin}/svc/rating`,
    progress: `${origin}/svc/progress`
  };
})();
