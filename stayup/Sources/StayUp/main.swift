import Common
import StayUpKit

MainActor.assumeIsolated { Agent.run(StayUpFeature()) }
