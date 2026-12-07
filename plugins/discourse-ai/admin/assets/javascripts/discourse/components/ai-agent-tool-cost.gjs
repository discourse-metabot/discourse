import Component from "@glimmer/component";
import { cached } from "@glimmer/tracking";
import { trustHTML } from "@ember/template";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import I18n, { i18n } from "discourse-i18n";

const MEDIUM_TOKEN_THRESHOLD = 8000;
const HIGH_TOKEN_THRESHOLD = 16000;
const TOOL_COUNT_THRESHOLD = 15;
const TOKEN_SCALE_MAX = 24000;
const TOOL_SCALE_MAX = 20;
// Fallback when there is no saved prompt to calibrate against.
const CHARS_PER_TOKEN = 4;

function formatTokens(count) {
  return new Intl.NumberFormat(I18n.currentBcp47Locale).format(count);
}

function markerPosition(value, maximum) {
  const percent = Math.min(100, (value / maximum) * 100);
  return trustHTML(`--tool-cost-marker-position: ${percent}%`);
}

export default class AiAgentToolCost extends Component {
  @cached
  get onDemandTools() {
    const ids = new Set(this.args.onDemandTools || []);
    return this.args.tools.filter((tool) => ids.has(tool.id));
  }

  // The server counts the saved prompt; edits are estimated with its token/character ratio.
  get systemPromptTokenCount() {
    const prompt = this.args.systemPrompt || "";
    const { savedSystemPrompt, savedSystemPromptTokenCount } = this.args;
    if (prompt === savedSystemPrompt) {
      return savedSystemPromptTokenCount ?? 0;
    }
    const tokensPerChar =
      savedSystemPrompt && savedSystemPromptTokenCount
        ? savedSystemPromptTokenCount / savedSystemPrompt.length
        : 1 / CHARS_PER_TOKEN;
    return Math.ceil(prompt.length * tokensPerChar);
  }

  @cached
  get toolEntries() {
    const { tools, mcpServers, subagentTool } = this.args;
    const onDemand = new Set(this.onDemandTools);
    return [
      ...tools.filter((tool) => !onDemand.has(tool)),
      ...(subagentTool ? [subagentTool] : []),
      ...mcpServers.map((server) => ({
        name: i18n("discourse_ai.ai_agent.mcp_server_cost_name", {
          name: server.name,
        }),
        tokenCount: server.selectedTokenCount,
        toolCount: server.selectedToolCount,
      })),
    ];
  }

  @cached
  get entries() {
    const entries = [...this.toolEntries];
    if (this.systemPromptTokenCount) {
      entries.unshift({
        name: i18n("discourse_ai.ai_agent.system_prompt_cost_name"),
        tokenCount: this.systemPromptTokenCount,
      });
    }
    return entries;
  }

  get onDemandEntry() {
    if (!this.onDemandTools.length) {
      return null;
    }
    return {
      name: i18n("discourse_ai.ai_agent.on_demand_cost_name"),
      tokenCount: this.onDemandTools.reduce(
        (total, tool) => total + tool.tokenCount,
        0
      ),
      toolCount: this.onDemandTools.length,
    };
  }

  get toolCount() {
    return this.toolEntries.reduce(
      (total, entry) => total + (entry.toolCount ?? 1),
      0
    );
  }

  get tokenCount() {
    return this.entries.reduce((total, entry) => total + entry.tokenCount, 0);
  }

  get includesAdditionalTools() {
    return this.toolCount !== this.args.tools.length;
  }

  get formattedTokenCount() {
    return formatTokens(this.tokenCount);
  }

  get tokenMarkerPosition() {
    return markerPosition(this.tokenCount, TOKEN_SCALE_MAX);
  }

  get toolMarkerPosition() {
    return markerPosition(this.toolCount, TOOL_SCALE_MAX);
  }

  get warning() {
    if (this.toolCount >= TOOL_COUNT_THRESHOLD) {
      return {
        title: "discourse_ai.ai_agent.tool_severity_too_many",
        body: "discourse_ai.ai_agent.tool_count_warning",
      };
    }
    if (this.tokenCount >= MEDIUM_TOKEN_THRESHOLD) {
      return {
        title:
          this.tokenCount >= HIGH_TOKEN_THRESHOLD
            ? "discourse_ai.ai_agent.tool_severity_high"
            : "discourse_ai.ai_agent.tool_severity_medium",
        body: "discourse_ai.ai_agent.tool_tokens_warning",
      };
    }
  }

  <template>
    {{#if this.tokenCount}}
      <details class="ai-agent-tool-cost">
        <summary>
          {{i18n
            "discourse_ai.ai_agent.tool_summary.context_estimate"
            tokens=this.formattedTokenCount
          }}
          {{#if this.includesAdditionalTools}}
            ·
            {{i18n
              "discourse_ai.ai_agent.tool_count_value"
              count=this.toolCount
            }}
          {{/if}}
          {{#if this.warning}}
            <span class="ai-agent-tool-cost__warning-title">
              {{i18n this.warning.title}}
            </span>
          {{/if}}
          <span aria-hidden="true" class="ai-agent-tool-cost__bar">
            <span
              class="ai-agent-tool-cost__marker --tokens"
              style={{this.tokenMarkerPosition}}
            >{{dIcon "caret-down"}}</span>
            <span
              class="ai-agent-tool-cost__marker --tools"
              style={{this.toolMarkerPosition}}
            >{{dIcon "caret-up"}}</span>
          </span>
        </summary>
        {{#if this.warning}}
          <p class="ai-agent-tool-cost__warning">{{i18n this.warning.body}}</p>
        {{/if}}
        <ul class="ai-agent-tool-cost__entries">
          {{#each this.entries as |entry|}}
            <li class="ai-agent-tool-cost__entry">
              <span>{{entry.name}}</span>
              <span class="ai-agent-tool-cost__tokens">
                {{#if entry.toolCount}}
                  {{i18n
                    "discourse_ai.ai_agent.mcp_server_cost_value"
                    tokens=(formatTokens entry.tokenCount)
                    count=entry.toolCount
                  }}
                {{else}}
                  {{i18n
                    "discourse_ai.ai_agent.mcp_server_tokens_only"
                    tokens=(formatTokens entry.tokenCount)
                  }}
                {{/if}}
              </span>
            </li>
          {{/each}}
          {{#if this.onDemandEntry}}
            <li class="ai-agent-tool-cost__entry --on-demand">
              <span>{{this.onDemandEntry.name}}</span>
              <span class="ai-agent-tool-cost__tokens">
                {{i18n
                  "discourse_ai.ai_agent.mcp_server_cost_value"
                  tokens=(formatTokens this.onDemandEntry.tokenCount)
                  count=this.onDemandEntry.toolCount
                }}
              </span>
            </li>
          {{/if}}
        </ul>
      </details>
    {{/if}}
  </template>
}
