// Port of the Kessels engine for GOLD, (c) Jeroen C. Kessels, v1.8, 22 March 2006
package com.kessels.gold.engine;

/** Grammar.RuleArray[] item. */
public record Rule(int head, int[] symbols, String description) { }
