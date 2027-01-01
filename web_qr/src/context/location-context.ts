import { createContext } from 'react'
import type { Location } from '../types'

export interface LocationContextValue {
  location: Location | null
  label: string
  isLoading: boolean
  error: string | null
  selector: string | null
  now: Date
}

export const LocationContext = createContext<LocationContextValue | null>(null)
