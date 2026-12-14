# Optional supporter passes

Part I is free. The title and the end of the chapter are the only places to open the support panel. The local build is a preview. Studio, an unpublished experience, zero IDs or duplicate IDs disable the shop. Preview mode creates no commerce remote and writes no player data.

| One-time pass | Proposed base price | Available after configuration |
| --- | --- | --- |
| Pro | 30 Robux | Crone can wear Cinder, Midnight or Winter, or switch back to Default. The chosen colors last for the session. |
| Ultra | 50 Robux | All Pro colors and a choice of one setting for Part II and one story for Part III. |

The panel describes Part II early access as a plan. No Part II build or early access gate exists. Votes inform development. They do not guarantee a feature. Pro and Ultra are separate passes, and a Pro player who buys Ultra would pay its full price again. The panel warns Pro owners, and Ultra owners see no offer for Pro.

## Before enabling sales

1. With owner approval, create two one-time passes for this experience in Creator Hub. Use the prices above. Describe only working benefits and keep the game itself free.
2. In `src/shared/SupportConfig.luau` replace both zero values in `Config.Passes` with the real pass IDs. Rebuild the place. The local preview shows the proposed base prices. A configured Player client requests the current for-sale price for each player, including any managed pricing. If the price lookup fails, an unavailable button replaces the purchase option.
3. In a private release candidate, verify no purchase prompt opens automatically. Check the displayed price against the Roblox prompt, cancel, then verify access and rejoin with authorized test accounts for each tier. Verify fallback with an unavailable pass. Do not spend Robux as part of unattended testing.
4. Exercise both votes, replace one, and rejoin to verify both choices. Attempt changes on a free account and confirm no privilege or vote appears. When a future chapter really exists, verify live pass ownership there before offering early access.

The server verifies access on join, purchase completion, refresh, skin selection and voting. Periodic checks also refresh paid access. No saved entitlement or permanent grant is inferred from a callback. The regular data store `ForgeWishes_v1` uses one key per voting account in the form `v1_<Roblox user ID>`. Each record contains only two fixed-choice fields, `II` and `III`, and is associated with the voting user ID. View these in Creator Hub’s Data Stores Manager. No messages, email address, links, or free-form contact information are collected or shown. This avoids exposing personal information to players.

[Roblox passes](https://create.roblox.com/docs/production/monetization/passes) describes ownership, trial access and purchase handling. [Regional pricing](https://create.roblox.com/docs/production/monetization/regional-pricing) covers price display. [Roblox Community Standards](https://about.roblox.com/community-standards) covers contact information and off-platform communication.
