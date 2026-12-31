using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.HttpOverrides;
using Microsoft.Extensions.Configuration;

public class TrustedProxyTests
{
    [Theory]
    [InlineData(null)]
    [InlineData("invalid")]
    [InlineData("0.0.0.0")]
    [InlineData("::")]
    public void HostedModeRejectsMissingOrInvalidPeer(string? ip)
    {
        var config = new ConfigurationManager { ["Proxy:Required"] = "true" };
        if (ip != null) config["Proxy:TrustedAddresses:0"] = ip;
        Assert.Throws<InvalidOperationException>(() => TrustedProxySettings.Read(config));
    }

    [Fact]
    public void DirectModeIgnoresForwardingAndOnlyExplicitPeersAreTrusted()
    {
        var config = new ConfigurationManager();
        var options = new ForwardedHeadersOptions();
        TrustedProxySettings.Apply(options, TrustedProxySettings.Read(config));
        Assert.Equal(ForwardedHeaders.None, options.ForwardedHeaders);
        config["Proxy:TrustedAddresses:0"] = "192.0.2.1";
        config["Proxy:TrustedAddress"] = "192.0.2.2";
        TrustedProxySettings.Apply(options, TrustedProxySettings.Read(config));
        Assert.Equal(2, options.KnownProxies.Count);
        Assert.Empty(options.KnownIPNetworks);
        Assert.Equal(1, options.ForwardLimit);
        Assert.True(options.ForwardedHeaders.HasFlag(ForwardedHeaders.XForwardedFor));
    }
}
