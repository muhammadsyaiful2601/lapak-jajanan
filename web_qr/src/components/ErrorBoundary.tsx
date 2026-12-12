import { Component, type ErrorInfo, type ReactNode } from 'react'

interface ErrorBoundaryProps {
  children: ReactNode
}

interface ErrorBoundaryState {
  hasError: boolean
  message: string
}

export class ErrorBoundary extends Component<
  ErrorBoundaryProps,
  ErrorBoundaryState
> {
  state: ErrorBoundaryState = {
    hasError: false,
    message: '',
  }

  static getDerivedStateFromError(error: Error): ErrorBoundaryState {
    return {
      hasError: true,
      message: error.message || 'Terjadi kesalahan tidak terduga.',
    }
  }

  componentDidCatch(error: Error, info: ErrorInfo) {
    console.error('ErrorBoundary caught runtime error:', error, info)
  }

  handleReload = () => {
    window.location.reload()
  }

  render() {
    if (this.state.hasError) {
      return (
        <div
          role="alert"
          style={{
            minHeight: '100vh',
            display: 'grid',
            placeItems: 'center',
            padding: '24px',
            background: '#faf6f0',
            color: '#2f241e',
            fontFamily: 'system-ui, -apple-system, sans-serif',
          }}
        >
          <div
            style={{
              maxWidth: '420px',
              width: '100%',
              background: '#ffffff',
              border: '1px solid #efe4d8',
              borderRadius: '16px',
              padding: '24px',
              textAlign: 'center',
              boxShadow: '0 4px 16px rgba(74, 45, 25, 0.08)',
            }}
          >
            <div style={{ fontSize: '36px', marginBottom: '12px' }} aria-hidden="true">
              ⚠️
            </div>
            <h1 style={{ fontSize: '20px', margin: '0 0 8px' }}>
              Aplikasi mengalami kendala
            </h1>
            <p style={{ fontSize: '14px', color: '#8b7b6f', margin: '0 0 18px' }}>
              {this.state.message}
            </p>
            <button
              type="button"
              onClick={this.handleReload}
              className="primary-button"
              style={{
                padding: '12px 20px',
                border: 0,
                borderRadius: '12px',
                background: '#7a2e16',
                color: '#ffffff',
                fontWeight: 700,
                cursor: 'pointer',
              }}
            >
              Muat Ulang Halaman
            </button>
          </div>
        </div>
      )
    }

    return this.props.children
  }
}
