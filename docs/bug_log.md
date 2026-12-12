# Bug log

## 1. Center-mode update pulse one clock late
- **Block:** pwm_timebase
- **Found by:** tb_pwm_timebase (pulse must come with cnt = 0)
- **Bug:** pulse appeared with cnt = 1 instead of cnt = 0
- **Fix:** set the pulse one clock earlier (going down, cnt == 1)


