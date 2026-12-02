import Common
import SpeakTypeKit

MainActor.assumeIsolated { Agent.run(SpeakTypeFeature()) }
