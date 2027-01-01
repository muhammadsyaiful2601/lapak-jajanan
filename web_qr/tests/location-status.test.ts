import assert from 'node:assert/strict'
import { describe, it } from 'node:test'
import { getLocationStatus } from '../src/lib/location-status'

const location = {
  is_open: true,
  open_time: '12:00:00',
  close_time: '15:00:00',
}

describe('WIB location status', () => {
  it('uses WIB hours regardless of the runtime timezone', () => {
    const openStatus = getLocationStatus(
      location,
      new Date('2027-01-01T05:30:00.000Z'),
    )
    const closedStatus = getLocationStatus(
      location,
      new Date('2027-01-01T08:30:00.000Z'),
    )

    assert.equal(openStatus.label, 'Buka')
    assert.equal(openStatus.isPreorder, false)
    assert.equal(closedStatus.label, 'Tutup • Mode PO')
    assert.equal(closedStatus.isPreorder, true)
  })

  it('handles operating hours that cross midnight', () => {
    const overnight = {
      ...location,
      open_time: '22:00:00',
      close_time: '02:00:00',
    }

    assert.equal(
      getLocationStatus(overnight, new Date('2027-01-01T17:00:00.000Z'))
        .isOpen,
      true,
    )
    assert.equal(
      getLocationStatus(overnight, new Date('2027-01-01T19:00:00.000Z'))
        .isOpen,
      false,
    )
  })

  it('honors the admin switch even during business hours', () => {
    const inactive = getLocationStatus(
      { ...location, is_open: false },
      new Date('2027-01-01T05:30:00.000Z'),
    )

    assert.equal(inactive.label, 'Tutup')
    assert.equal(inactive.isOpen, false)
  })
})
