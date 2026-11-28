-- KEYS = hold keys for each seat: hold:{show_id}:{seat_id}
-- ARGV = hold_token, ttl_seconds
-- Call EVAL script #keys hold_token ttl
for i, key in ipairs(KEYS) do
  if redis.call('EXISTS', key) == 1 then
    return 0
  end
end
for i, key in ipairs(KEYS) do
  redis.call('SET', key, ARGV[1], 'EX', tonumber(ARGV[2]), 'NX')
end
return 1
