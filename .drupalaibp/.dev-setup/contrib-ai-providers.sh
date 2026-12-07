#!/usr/bin/env bash
# Sets up the AI providers from the answers to the install questions:
#   OPENAI_API_KEY, ANTHROPIC_API_KEY, GEMINI_API_KEY  (empty = skip)
#   OLLAMA_URL           (empty = skip), e.g. http://host.docker.internal:11434
#   AI_DEFAULT_PROVIDER  openai | anthropic | gemini | ollama | echoai
#
# For each provider with a key, it adds and enables the provider module and a
# Key entity that reads the key from the environment (.ddev/.env), so the key
# is never stored in the database. Then it sets the default provider's own
# default models for every operation type the provider lists. EchoAI (ai_test)
# needs no key and answers with the input, for tests without costs.
#
# Run it again after changing the keys in .ddev/.env (then `ddev restart`):
#   ddev exec bash .dev-setup/contrib-ai-providers.sh
#
# Part of https://github.com/ivanboring/marcus-drupal-dev-setup
set -uo pipefail
cd /var/www/html

declare -A modules=([openai]=ai_provider_openai [anthropic]=ai_provider_anthropic [gemini]=gemini_provider [ollama]=ai_provider_ollama)
declare -A keys=([openai]=OPENAI_API_KEY [anthropic]=ANTHROPIC_API_KEY [gemini]=GEMINI_API_KEY)

for provider in openai anthropic gemini ollama; do
  if [[ "$provider" == ollama ]]; then
    [[ -n "${OLLAMA_URL:-}" ]] || continue
  else
    var="${keys[$provider]}"
    [[ -n "${!var:-}" ]] || continue
  fi
  module="${modules[$provider]}"
  if [[ ! -d "web/modules/contrib/${module}" ]]; then
    composer require "drupal/${module}" --no-interaction || { echo "providers: could not add ${module}"; continue; }
  fi
  drush pm:enable -y "$module" >/dev/null && echo "providers: enabled ${module}"
done

drush pm:enable -y ai_test >/dev/null 2>&1 && echo "providers: enabled ai_test (EchoAI)"

script="$(mktemp --suffix=.php)"
cat > "$script" <<'PHP'
<?php

/**
 * @file
 * Points the providers at environment keys and sets the default models.
 */

use Drupal\key\Entity\Key;

$providers = [
  'openai' => ['module' => 'ai_provider_openai', 'env' => 'OPENAI_API_KEY'],
  'anthropic' => ['module' => 'ai_provider_anthropic', 'env' => 'ANTHROPIC_API_KEY'],
  'gemini' => ['module' => 'gemini_provider', 'env' => 'GEMINI_API_KEY'],
];
$module_handler = \Drupal::moduleHandler();
$manager = \Drupal::service('ai.provider');
$defaults = [];

foreach ($providers as $id => $info) {
  if ((string) getenv($info['env']) === '' || !$module_handler->moduleExists($info['module'])) {
    continue;
  }
  $key_id = strtolower($info['env']);
  if (!Key::load($key_id)) {
    Key::create([
      'id' => $key_id,
      'label' => $info['env'],
      'description' => 'Reads ' . $info['env'] . ' from the environment (.ddev/.env).',
      'key_type' => 'authentication',
      'key_provider' => 'env',
      'key_provider_settings' => ['env_variable' => $info['env'], 'base64_encoded' => FALSE, 'strip_line_breaks' => TRUE],
    ])->save();
  }
  $setup = $manager->createInstance($id)->getSetupData();
  \Drupal::configFactory()->getEditable($info['module'] . '.settings')
    ->set($setup['key_config_name'] ?? 'api_key', $key_id)
    ->save();
  $defaults[$id] = $setup['default_models'] ?? [];
  echo "providers: {$id} reads its key from {$info['env']}\n";
}

$ollama_url = (string) getenv('OLLAMA_URL');
if ($ollama_url !== '' && $module_handler->moduleExists('ai_provider_ollama')) {
  $parts = parse_url($ollama_url);
  \Drupal::configFactory()->getEditable('ai_provider_ollama.settings')
    ->set('host_name', ($parts['scheme'] ?? 'http') . '://' . ($parts['host'] ?? 'host.docker.internal'))
    ->set('port', (string) ($parts['port'] ?? 11434))
    ->save();
  echo "providers: ollama at {$ollama_url}\n";
}

// The default provider: the chosen one when it is set up, otherwise the first
// provider with a key, otherwise EchoAI.
$chosen = (string) getenv('AI_DEFAULT_PROVIDER');
$default = isset($defaults[$chosen]) ? $chosen : (array_key_first($defaults) ?? 'echoai');
if ($chosen === 'ollama' && $module_handler->moduleExists('ai_provider_ollama')) {
  $default = 'ollama';
}
$models = $defaults[$default] ?? [];
if ($models === []) {
  // EchoAI and Ollama list no default models: use the first chat model.
  try {
    $first = array_key_first($manager->createInstance($default)->getConfiguredModels('chat'));
    if ($first !== NULL) {
      $models = array_fill_keys(['chat', 'chat_with_tools', 'chat_with_structured_response', 'chat_with_complex_json'], $first);
    }
  }
  catch (\Throwable $e) {
    echo "providers: could not list the models of {$default}: {$e->getMessage()}\n";
  }
}
$settings = \Drupal::configFactory()->getEditable('ai.settings');
$operation_types = $settings->get('default_providers') ?? [];
foreach ($models as $operation_type => $model_id) {
  $operation_types[$operation_type] = ['provider_id' => $default, 'model_id' => $model_id];
}
$settings->set('default_providers', $operation_types)->save();
echo 'providers: default provider ' . $default . ' for ' . (count($models) ?: 'no') . " operation types\n";
PHP
drush php:script "$script"
rm -f "$script"
