import Common
import ClipShelfKit

MainActor.assumeIsolated { Agent.run(ClipShelfFeature()) }
