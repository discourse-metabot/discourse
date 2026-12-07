import { array } from "@ember/helper";
import { render } from "@ember/test-helpers";
import { module, test } from "qunit";
import { setupRenderingTest } from "discourse/tests/helpers/component-test";
import AiAgentToolCost from "discourse/plugins/discourse-ai/discourse/components/ai-agent-tool-cost";

module("Integration | Component | AiAgentToolCost", function (hooks) {
  setupRenderingTest(hooks);

  test("shows the combined tool count before expanding the cost breakdown", async function (assert) {
    const tools = [{ name: "Read", tokenCount: 74 }];
    const mcpServers = [
      { name: "Sample server", selectedToolCount: 5, selectedTokenCount: 750 },
    ];

    await render(
      <template>
        <AiAgentToolCost @mcpServers={{mcpServers}} @tools={{tools}} />
      </template>
    );

    assert.dom(".ai-agent-tool-cost summary").includesText("6 tools");
  });

  test("counts the system prompt and leaves on-demand tools out of the total", async function (assert) {
    const tools = [
      { id: "Read", name: "Read", tokenCount: 100 },
      { id: "EditPost", name: "Edit Post", tokenCount: 500 },
    ];
    const onDemandTools = ["EditPost"];

    await render(
      <template>
        <AiAgentToolCost
          @mcpServers={{(array)}}
          @onDemandTools={{onDemandTools}}
          @savedSystemPrompt="You are helpful"
          @savedSystemPromptTokenCount={{1200}}
          @systemPrompt="You are helpful"
          @tools={{tools}}
        />
      </template>
    );

    assert
      .dom(".ai-agent-tool-cost summary")
      .includesText("1,300 tokens", "system prompt plus upfront tools");
    assert
      .dom(".ai-agent-tool-cost__entry.--on-demand")
      .includesText("500 tokens, 1 tool");
  });
});
