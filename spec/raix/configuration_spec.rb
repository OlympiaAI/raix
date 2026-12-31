# frozen_string_literal: true

RSpec.describe Raix::Configuration do
  describe "#client?" do
    context "with RubyLLM configured via OpenRouter API key" do
      it "returns true" do
        configuration = described_class.new(fallback: nil)
        configuration.ruby_llm_config = RubyLLM::Configuration.new
        configuration.ruby_llm_config.openrouter_api_key = "test_key"
        expect(configuration.client?).to eq true
      end
    end

    context "with RubyLLM configured via OpenAI API key" do
      it "returns true" do
        configuration = described_class.new(fallback: nil)
        configuration.ruby_llm_config = RubyLLM::Configuration.new
        configuration.ruby_llm_config.openai_api_key = "test_key"
        expect(configuration.client?).to eq true
      end
    end

    context "without any API configuration" do
      it "returns false" do
        configuration = described_class.new(fallback: nil)
        configuration.ruby_llm_config = RubyLLM::Configuration.new
        # Clear all API keys
        configuration.ruby_llm_config.openai_api_key = nil
        configuration.ruby_llm_config.openrouter_api_key = nil
        configuration.ruby_llm_config.anthropic_api_key = nil
        configuration.ruby_llm_config.gemini_api_key = nil
        expect(configuration.client?).to eq false
      end
    end
  end

  # See #39. Every class had its own copy of the defaults, so the values from
  # Raix.configure were ignored.
  describe "fallback to the global configuration" do
    let(:chat_class) { Class.new { include Raix::ChatCompletion } }
    let(:global_model) { "meta-llama/llama-3.3-70b-instruct:free" }

    around do |example|
      original = Raix.configuration
      Raix.configuration = described_class.new
      example.run
    ensure
      Raix.configuration = original
    end

    it "uses the global settings in a class that does not set its own" do
      ruby_llm_config = RubyLLM::Configuration.new
      Raix.configure do |config|
        config.model = global_model
        config.max_tokens = 500
        config.max_completion_tokens = 2000
        config.max_tool_calls = 10
        config.ruby_llm_config = ruby_llm_config
      end

      expect(chat_class.new.configuration).to have_attributes(
        model: global_model,
        max_tokens: 500,
        max_completion_tokens: 2000,
        max_tool_calls: 10,
        ruby_llm_config: be(ruby_llm_config)
      )
    end

    it "prefers the settings of the class over the global ones" do
      Raix.configure do |config|
        config.model = global_model
        config.max_tool_calls = 10
      end
      chat_class.configure { |config| config.model = "anthropic/claude-3-opus" }

      expect(chat_class.new.configuration).to have_attributes(model: "anthropic/claude-3-opus", max_tool_calls: 10)
    end

    it "uses the defaults when nothing is set" do
      expect(chat_class.new.configuration).to have_attributes(
        model: described_class::DEFAULT_MODEL,
        max_tokens: described_class::DEFAULT_MAX_TOKENS,
        max_completion_tokens: described_class::DEFAULT_MAX_COMPLETION_TOKENS,
        max_tool_calls: described_class::DEFAULT_MAX_TOOL_CALLS,
        ruby_llm_config: be(RubyLLM.config)
      )
    end

    it "sends the global model and token limit with the request" do
      Raix.configure do |config|
        config.model = global_model
        config.max_completion_tokens = 2000
      end
      message = instance_double("RubyLLM::Message", content: "ok", tool_calls: nil, tool_call?: false,
                                                    tokens: RubyLLM::Tokens.new(input: 1, output: 1),
                                                    model: global_model, raw_reasoning: nil, thinking: nil, raw: nil)
      chat = instance_double("RubyLLM::Chat", add_message: nil, with_max_output_tokens: nil, generate: message)
      allow(RubyLLM).to receive(:chat).and_return(chat)

      chat_class.new.chat_completion(messages: [{ user: "hi" }])

      expect(RubyLLM).to have_received(:chat).with(hash_including(model: global_model)).at_least(:once)
      expect(chat).to have_received(:with_max_output_tokens).with(2000)
    end
  end
end
