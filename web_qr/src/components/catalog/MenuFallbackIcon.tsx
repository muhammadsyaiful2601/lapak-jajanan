import { CupSoda, Soup, Utensils } from 'lucide-react'

const DRINK_PATTERN =
  /\b(es|teh|kopi|coffee|latte|matcha|jus|juice|soda|sirup|minuman|boba|milk|susu|cokelat|coklat|chocolate|lemon|jeruk|wedang|smoothie|americano|cappuccino|mocha|float)\b/i
const SOUP_PATTERN =
  /\b(kuah|bakso|pentol|soto|sup|soup|mie|mi|ramen|rawon|gulai|kari|curry|seblak)\b/i

interface MenuFallbackIconProps {
  name?: string | null
  className?: string
}

export function MenuFallbackIcon({ name, className }: MenuFallbackIconProps) {
  const label = name ?? ''
  const Icon = DRINK_PATTERN.test(label)
    ? CupSoda
    : SOUP_PATTERN.test(label)
      ? Soup
      : Utensils

  return <Icon className={className} strokeWidth={1.75} aria-hidden="true" />
}
