using System.Net;
using Microsoft.AspNetCore.HttpOverrides;

public static class TrustedProxySettings
{
    public static IPAddress[] Read(IConfiguration config)
    {
        var peers = config.GetSection("Proxy:TrustedAddresses").Get<string[]>() ?? [];
        if (config["Proxy:TrustedAddress"] is { Length: > 0 } legacy)
            peers = [.. peers, legacy];
        if (config.GetValue<bool>("Proxy:Required") && peers.Length == 0)
            throw new InvalidOperationException("Configure Proxy__TrustedAddresses__0 before starting behind a proxy.");
        return peers.Select(peer =>
        {
            if (!IPAddress.TryParse(peer, out var address))
                throw new InvalidOperationException("Invalid trusted proxy IP.");
            var ip = address.IsIPv4MappedToIPv6 ? address.MapToIPv4() : address;
            if (ip.Equals(IPAddress.Any) || ip.Equals(IPAddress.IPv6Any))
                throw new InvalidOperationException("Unspecified trusted proxy IP.");
            return ip;
        }).Distinct().ToArray();
    }

    public static void Apply(ForwardedHeadersOptions options, IPAddress[] proxies)
    {
        // No trusted peer means direct connections only. Never enable an empty allowlist.
        options.ForwardedHeaders = ForwardedHeaders.None;
        if (proxies.Length == 0) return;
        options.ForwardLimit = 1;
        options.KnownIPNetworks.Clear();
        options.KnownProxies.Clear();
        foreach (var proxy in proxies) options.KnownProxies.Add(proxy);
        options.ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto;
    }
}
