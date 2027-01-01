import type { Location } from '../types'

export type LocationStatus = {
  isOpen: boolean
  isPreorder: boolean
  label: 'Buka' | 'Tutup' | 'Tutup • Mode PO'
}

type OperatingHours = Pick<Location, 'is_open' | 'open_time' | 'close_time'>

function parseClockToMinutes(clock: string): number | null {
  const match = /^(\d{1,2}):(\d{2})(?::\d{2}(?:\.\d+)?)?$/.exec(clock)
  if (!match) return null

  const hour = Number(match[1])
  const minute = Number(match[2])
  if (hour > 23 || minute > 59) return null
  return hour * 60 + minute
}

function currentWibMinutes(now: Date): number {
  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Asia/Jakarta',
    hour: '2-digit',
    minute: '2-digit',
    hourCycle: 'h23',
  }).formatToParts(now)
  const hour = Number(parts.find((part) => part.type === 'hour')?.value)
  const minute = Number(parts.find((part) => part.type === 'minute')?.value)
  return hour * 60 + minute
}

export function getLocationStatus(
  location: OperatingHours,
  now: Date = new Date(),
): LocationStatus {
  if (!location.is_open) {
    return { isOpen: false, isPreorder: true, label: 'Tutup' }
  }

  const open = parseClockToMinutes(location.open_time)
  const close = parseClockToMinutes(location.close_time)
  const current = currentWibMinutes(now)
  const isOpen =
    open !== null &&
    close !== null &&
    open !== close &&
    (close > open
      ? current >= open && current < close
      : current >= open || current < close)

  return {
    isOpen,
    isPreorder: !isOpen,
    label: isOpen ? 'Buka' : 'Tutup • Mode PO',
  }
}
