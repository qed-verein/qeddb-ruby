PaperTrail.serializer = PaperTrail::Serializers::JSON

module PaperTrail
  class Version
    def self.policy_class
      VersionPolicy
    end
  end
end
