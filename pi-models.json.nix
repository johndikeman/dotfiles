# pi custom model overrides, consumed via services.dude2-agent.piModelsJson
# (declarative ~/.pi/agent/models.json). apiKey values use pi's config value
# syntax: "$ENV_VAR" interpolates from the agent's environment, so no secrets
# live in this repo or the nix store. migrated from the runtime-managed
# ~/.pi/agent/models.json on 2026-11-29 (kimi maxTokens cap included).
{
  providers = {
    verda = {
      baseUrl = "https://containers.datacrunch.io/verda-qwen35/v1";
      api = "openai-completions";
      apiKey = "\$VERDA_API_KEY";
      authHeader = true;
      models = [
        {
          id = "qwen3.5:122b";
          name = "Qwen 3.5 122B (Verda)";
          reasoning = true;
          input = [ "text" "image" ];
          contextWindow = 256000;
          maxTokens = 32768;
        }
      ];
    };
    openrouter.models = [
      {
        id = "stealth/ox-alpha";
        name = "Ox Alpha";
        api = "openai-completions";
        baseUrl = "https://openrouter.ai/api/v1";
        reasoning = true;
        thinkingLevelMap = { off = null; minimal = null; low = "low"; medium = null; high = "high"; xhigh = null; max = "max"; };
        input = [ "text" "image" ];
        cost = { input = 0; output = 0; cacheRead = 0; cacheWrite = 0; };
        contextWindow = 1048576;
        maxTokens = 131072;
        compat = { supportsDeveloperRole = false; thinkingFormat = "openrouter"; };
      }
      {
        id = "moonshotai/kimi-k3.1-pro";
        name = "Kimi K3.1 Pro (OpenRouter)";
        api = "openai-completions";
        baseUrl = "https://openrouter.ai/api/v1";
        reasoning = true;
        input = [ "text" "image" ];
        contextWindow = 1000000;
        # capped: openrouter's affordability pre-check 402s when remaining
        # credit can't cover maxTokens x output price (see task-dude2-kimi r5)
        maxTokens = 65536;
        cost = { input = 1.0; output = 5.0; cacheRead = 0.1; cacheWrite = 0.1; };
        thinkingLevelMap = { off = null; minimal = null; low = "low"; medium = "medium"; high = "high"; xhigh = null; max = "max"; };
      }
      {
        id = "deepseek/deepseek-v4.1-flash-1017";
        name = "DeepSeek V4.1 Flash 1017 (OpenRouter)";
        api = "openai-completions";
        baseUrl = "https://openrouter.ai/api/v1";
        reasoning = true;
        input = [ "text" "image" ];
        contextWindow = 1048576;
        maxTokens = 65536;
        # pi divides these USD-per-1M-token rates by 1e6 (see calculateCost).
        # openrouter's per-token prices (1.5e-7 / 6e-7 / 3e-9) scaled to /1M.
        cost = { input = 0.15; output = 0.6; cacheRead = 0.003; cacheWrite = 0.003; };
        thinkingLevelMap = { off = null; minimal = null; low = "low"; medium = "medium"; high = "high"; xhigh = null; max = "max"; };
        compat = { supportsDeveloperRole = false; thinkingFormat = "openrouter"; };
      }
    ];
  };
}
