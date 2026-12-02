import Common
import HuePickKit

MainActor.assumeIsolated { Agent.run(HuePickFeature()) }
