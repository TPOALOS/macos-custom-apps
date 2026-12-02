import Common
import GrabTextKit

MainActor.assumeIsolated { Agent.run(GrabTextFeature()) }
