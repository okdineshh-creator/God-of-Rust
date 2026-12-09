--!strict
-- Token-bucket rate limiter for remote calls. Pure logic: the caller passes
-- the clock, so the server uses os.clock() and the tests use a fake one.
--
-- Each key (a remote action kind) has a sustained rate and a burst. A call
-- that finds the bucket empty is dropped and counted.

local RateLimiter = {}
RateLimiter.__index = RateLimiter

export type Limit = { Rate: number, Burst: number }

type Bucket = { tokens: number, last: number }

export type RateLimiter = typeof(setmetatable(
	{} :: { limits: { [string]: Limit }, fallback: Limit, buckets: { [string]: Bucket }, dropped: number },
	RateLimiter
))

function RateLimiter.new(limits: { [string]: Limit }, fallback: Limit): RateLimiter
	return setmetatable({ limits = limits, fallback = fallback, buckets = {}, dropped = 0 }, RateLimiter)
end

-- True when the call may go ahead.
function RateLimiter.Allow(self: RateLimiter, key: string, now: number): boolean
	local limit = self.limits[key] or self.fallback
	local bucket = self.buckets[key]
	if not bucket then
		bucket = { tokens = limit.Burst, last = now }
		self.buckets[key] = bucket
	end
	local elapsed = math.max(0, now - bucket.last)
	bucket.tokens = math.min(limit.Burst, bucket.tokens + elapsed * limit.Rate)
	bucket.last = now
	if bucket.tokens < 1 then
		self.dropped += 1
		return false
	end
	bucket.tokens -= 1
	return true
end

function RateLimiter.Dropped(self: RateLimiter): number
	return self.dropped
end

function RateLimiter.Reset(self: RateLimiter)
	table.clear(self.buckets)
	self.dropped = 0
end

return RateLimiter
