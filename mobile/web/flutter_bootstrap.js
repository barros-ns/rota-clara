{{flutter_js}}
{{flutter_build_config}}

window.addEventListener('flutter-first-frame', () => {
  document.getElementById('startup')?.remove();
}, { once: true });

function showStartupError(error) {
  const status = document.getElementById('startup-status');
  if (status) {
    status.textContent = 'Não foi possível iniciar. Recarregue a página para tentar novamente.';
  }
  console.error('Falha ao inicializar o Rota Clara.', error);
}

_flutter.loader.load({
  onEntrypointLoaded: async function(engineInitializer) {
    try {
      const appRunner = await engineInitializer.initializeEngine();
      await appRunner.runApp();
    } catch (error) {
      showStartupError(error);
    }
  }
}).catch(showStartupError);
