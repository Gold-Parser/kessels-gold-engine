# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name = 'gold_engine'
  spec.version = '1.8.0'
  spec.summary = 'Ruby port of the Kessels engine for GOLD (DFA tokenizer + LALR parser), UTF-16 based'
  spec.authors = ['Port of the engine by Jeroen C. Kessels']
  spec.license = 'MIT'
  spec.required_ruby_version = '>= 3.2'
  spec.files = Dir['lib/**/*.rb']
  spec.require_paths = ['lib']
end
